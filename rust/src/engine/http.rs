//! Minimal HTTP/1.1 GET istemcisi.
//!
//! Indexer API çağrıları (Newznab caps/arama) ve NZB indirme tek atımlık
//! HTTPS GET'lerdir. reqwest gibi yeni bir bağımlılık eklemek yerine mevcut
//! tokio + rustls yığını üzerinde küçük bir istemci tutulur; gzip istenmez
//! (`Accept-Encoding: identity`), her istek yeni bağlantıdır
//! (`Connection: close`).
//!
//! Gizlilik kuralı: URL'ler sorgu kısmında API anahtarı taşıyabilir. Hata
//! türleri URL, yanıt gövdesi veya `Location` başlığı içermez; yalnızca
//! statik bağlam ve durum kodu taşır.

use std::io;
use std::sync::{Arc, OnceLock, RwLock};
use std::time::Duration;

use thiserror::Error;
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt, BufReader};
use tokio::net::TcpStream;
use tokio_rustls::rustls;
use tokio_rustls::rustls::pki_types::ServerName;
use tokio_rustls::TlsConnector;

const MAX_HEADER_BYTES: usize = 64 * 1024;
const MAX_REDIRECTS: u32 = 5;
const DEFAULT_USER_AGENT: &str = "zanzibarr/1.1 (+https://zanzibarr.app)";
static HTTP_USER_AGENT: OnceLock<RwLock<String>> = OnceLock::new();

fn user_agent_lock() -> &'static RwLock<String> {
    HTTP_USER_AGENT.get_or_init(|| RwLock::new(DEFAULT_USER_AGENT.to_string()))
}

pub(crate) fn set_user_agent(value: &str) -> Result<(), String> {
    let value = value.trim();
    if value.is_empty() {
        *user_agent_lock().write().expect("user agent lock") =
            DEFAULT_USER_AGENT.to_string();
        return Ok(());
    }
    if value.len() > 200 {
        return Err("User-Agent must be at most 200 characters".to_string());
    }
    if !value.bytes().all(|byte| (0x20..=0x7e).contains(&byte)) {
        return Err("User-Agent must contain only visible ASCII characters".to_string());
    }
    *user_agent_lock().write().expect("user agent lock") = value.to_string();
    Ok(())
}

fn user_agent() -> String {
    user_agent_lock()
        .read()
        .expect("user agent lock")
        .clone()
}

#[derive(Debug, Error)]
pub enum HttpError {
    #[error("invalid URL: {0}")]
    InvalidUrl(&'static str),
    #[error("network error: {0}")]
    Io(#[from] io::Error),
    #[error("TLS handshake failed: {0}")]
    Tls(String),
    #[error("malformed HTTP response: {0}")]
    Malformed(&'static str),
    #[error("response size limit exceeded (limit {limit} bytes)")]
    TooLarge { limit: usize },
    #[error("too many redirects")]
    TooManyRedirects,
    #[error("request timed out")]
    Timeout,
}

pub struct HttpResponse {
    pub status: u16,
    pub headers: Vec<(String, String)>,
    pub body: Vec<u8>,
}

impl HttpResponse {
    /// Başlık değerini büyük/küçük harf duyarsız arar.
    pub fn header(&self, name: &str) -> Option<&str> {
        self.headers
            .iter()
            .find(|(key, _)| key.eq_ignore_ascii_case(name))
            .map(|(_, value)| value.as_str())
    }
}

/// Ayrıştırılmış URL; `target` yol + sorguyu birlikte taşır.
struct ParsedUrl<'a> {
    https: bool,
    host: &'a str,
    port: u16,
    target: &'a str,
}

fn parse_url(url: &str) -> Result<ParsedUrl<'_>, HttpError> {
    let (https, rest) = if let Some(rest) = url.strip_prefix("https://") {
        (true, rest)
    } else if let Some(rest) = url.strip_prefix("http://") {
        (false, rest)
    } else {
        return Err(HttpError::InvalidUrl("scheme must be http/https"));
    };
    let (authority, target) = match rest.find('/') {
        Some(idx) => (&rest[..idx], &rest[idx..]),
        None => (rest, "/"),
    };
    // userinfo (user:pass@host) kullanılmaz; varsa atılır.
    let authority = authority.rsplit('@').next().unwrap_or(authority);
    let (host, port) = match authority.rsplit_once(':') {
        Some((host, port)) => {
            let port: u16 = port
                .parse()
                .map_err(|_| HttpError::InvalidUrl("invalid port"))?;
            (host, port)
        }
        None => (authority, if https { 443 } else { 80 }),
    };
    if host.is_empty() {
        return Err(HttpError::InvalidUrl("host is empty"));
    }
    Ok(ParsedUrl {
        https,
        host,
        port,
        target,
    })
}

/// İki URL aynı HTTP origin'ine mi ait? Kimlik bilgisi yalnızca bu durumda
/// bir bağlantıdan diğerine taşınabilir; yol ve sorgu karşılaştırılmaz.
pub(crate) fn same_origin(a: &str, b: &str) -> bool {
    match (parse_url(a), parse_url(b)) {
        (Ok(a), Ok(b)) => {
            a.https == b.https && a.port == b.port && a.host.eq_ignore_ascii_case(b.host)
        }
        _ => false,
    }
}

/// 3xx `Location` değerini tam URL'ye çözer. Mutlak URL'ler olduğu gibi
/// döner; kök-göreli ve yol-göreli biçimler yönlendiren URL'ye göre kurulur.
fn resolve_redirect(base: &ParsedUrl, location: &str) -> Result<String, HttpError> {
    let location = location.trim();
    if location.is_empty() {
        return Err(HttpError::Malformed("empty Location header"));
    }
    if location.starts_with("http://") || location.starts_with("https://") {
        return Ok(location.to_string());
    }
    let scheme = if base.https { "https" } else { "http" };
    let default_port = if base.https { 443 } else { 80 };
    let port = if base.port == default_port {
        String::new()
    } else {
        format!(":{}", base.port)
    };
    if location.starts_with('/') {
        return Ok(format!("{scheme}://{}{port}{location}", base.host));
    }
    // Yol-göreli: base target'ın sorgusuz dizinine göre.
    let path = base.target.split('?').next().unwrap_or("/");
    let dir = match path.rfind('/') {
        Some(idx) => &path[..=idx],
        None => "/",
    };
    Ok(format!("{scheme}://{}{port}{dir}{location}", base.host))
}

/// Kök sertifikalar `webpki-roots`'tan gelir (platform bağımsız) — NNTP
/// bağlayıcısıyla aynı yaklaşım.
fn tls_connector() -> TlsConnector {
    let mut roots = rustls::RootCertStore::empty();
    roots.extend(webpki_roots::TLS_SERVER_ROOTS.iter().cloned());
    let config = rustls::ClientConfig::builder()
        .with_root_certificates(roots)
        .with_no_client_auth();
    TlsConnector::from(Arc::new(config))
}

/// Verilen URL'ye GET atar; 3xx yönlendirmeleri en çok [`MAX_REDIRECTS`]
/// kez izler. Son yanıtı (2xx/4xx/5xx) olduğu gibi döndürür — durum kodunun
/// yorumu çağırana aittir.
pub async fn http_get(
    url: &str,
    max_bytes: usize,
    timeout: Duration,
) -> Result<HttpResponse, HttpError> {
    http_request("GET", url, &[], &[], max_bytes, timeout).await
}

/// İstek yöntemi + ek başlıklar + gövde tanımlayan genel HTTP isteği.
///
/// Yönlendirme kuralları (RFC 7231 izleyicisi davranış):
/// - 301/302/303: sonraki istek GET'e düşer ve gövde atılır (tarayıcı
///   uyumlu; POST'un yanıt akışına yönlenmesi bu kurala girer).
/// - 307/308: yöntem ve gövde korunarak aynı istek yeniden gönderilir.
///
/// `extra_headers` varsayılan başlıkları isimle ezar (bkz. [`exchange_full`]).
pub async fn http_request(
    method: &str,
    url: &str,
    extra_headers: &[(&str, &str)],
    body: &[u8],
    max_bytes: usize,
    timeout: Duration,
) -> Result<HttpResponse, HttpError> {
    match tokio::time::timeout(timeout, http_request_inner(method, url, extra_headers, body, max_bytes))
        .await
    {
        Ok(result) => result,
        Err(_) => Err(HttpError::Timeout),
    }
}

async fn http_request_inner(
    method: &str,
    url: &str,
    extra_headers: &[(&str, &str)],
    body: &[u8],
    max_bytes: usize,
) -> Result<HttpResponse, HttpError> {
    let mut current = url.to_string();
    let mut method = method.to_string();
    let mut body = body.to_vec();
    for _ in 0..=MAX_REDIRECTS {
        let parsed = parse_url(&current)?;
        let default_port = if parsed.https { 443 } else { 80 };
        let host_header = if parsed.port == default_port {
            parsed.host.to_string()
        } else {
            format!("{}:{}", parsed.host, parsed.port)
        };

        let tcp = TcpStream::connect((parsed.host, parsed.port)).await?;
        tcp.set_nodelay(true).ok();
        let response = if parsed.https {
            let server_name = ServerName::try_from(parsed.host.to_string())
                .map_err(|_| HttpError::InvalidUrl("invalid server name"))?;
            let mut tls = tls_connector()
                .connect(server_name, tcp)
                .await
                .map_err(|error| HttpError::Tls(error.to_string()))?;
            exchange_full(
                &mut tls,
                &host_header,
                parsed.target,
                max_bytes,
                &method,
                extra_headers,
                &body,
            )
            .await?
        } else {
            let mut plain = tcp;
            exchange_full(
                &mut plain,
                &host_header,
                parsed.target,
                max_bytes,
                &method,
                extra_headers,
                &body,
            )
            .await?
        };

        match response.status {
            301..=303 => {
                let location = response
                    .header("location")
                    .ok_or(HttpError::Malformed("redirect has no Location"))?;
                current = resolve_redirect(&parsed, location)?;
                // Tarayıcı uyumlu: yönlendirmeden sonra istek GET'e düşer.
                if method != "GET" {
                    method = "GET".to_string();
                    body.clear();
                }
            }
            307 | 308 => {
                let location = response
                    .header("location")
                    .ok_or(HttpError::Malformed("redirect has no Location"))?;
                current = resolve_redirect(&parsed, location)?;
            }
            _ => return Ok(response),
        }
    }
    Err(HttpError::TooManyRedirects)
}

/// Tek bağlantı üzerinde istek/yanıt turu. TLS'siz akışlarla da
/// çalışabildiği için birim testleri `duplex` ile ağsız yapılır.
#[cfg(test)]
async fn exchange<S>(
    stream: &mut S,
    host_header: &str,
    target: &str,
    max_bytes: usize,
) -> Result<HttpResponse, HttpError>
where
    S: AsyncRead + AsyncWrite + Unpin,
{
    exchange_full(stream, host_header, target, max_bytes, "GET", &[], &[])
        .await
}

/// Ek başlıklarla ve gövdeyle istek turu ([`exchange`]ın genel hali).
///
/// `extra_headers` varsayılan başlıkları İSİMLE ezar (ör. başka bir
/// `User-Agent`); gövdesi olan isteklere `Content-Length` otomatik eklenir.
async fn exchange_full<S>(
    stream: &mut S,
    host_header: &str,
    target: &str,
    max_bytes: usize,
    method: &str,
    extra_headers: &[(&str, &str)],
    body: &[u8],
) -> Result<HttpResponse, HttpError>
where
    S: AsyncRead + AsyncWrite + Unpin,
{
    // Başlık listesi: varsayılanlar + ezme/ekleme yapan ek başlıklar.
    let mut headers: Vec<(String, String)> = vec![
        ("User-Agent".into(), user_agent()),
        ("Accept".into(), "*/*".into()),
        ("Accept-Encoding".into(), "identity".into()),
        ("Connection".into(), "close".into()),
    ];
    if !body.is_empty() {
        headers.push(("Content-Length".into(), body.len().to_string()));
    }
    for (name, value) in extra_headers {
        if let Some(existing) = headers
            .iter_mut()
            .find(|(key, _)| key.eq_ignore_ascii_case(name))
        {
            existing.1 = value.to_string();
        } else {
            headers.push((name.to_string(), value.to_string()));
        }
    }

    let mut request = format!("{method} {target} HTTP/1.1\r\nHost: {host_header}\r\n");
    for (name, value) in &headers {
        // Başlık enjeksiyonuna karşı ad/değer içinde satır sonu-barındırılmaz.
        if name.contains('\r') || name.contains('\n') || value.contains('\r') || value.contains('\n')
        {
            return Err(HttpError::InvalidUrl("header contains newline"));
        }
        request.push_str(&format!("{name}: {value}\r\n"));
    }
    request.push_str("\r\n");
    stream.write_all(request.as_bytes()).await?;
    if !body.is_empty() {
        stream.write_all(body).await?;
    }
    stream.flush().await?;

    let mut reader = BufReader::new(stream);
    let status_line = read_line(&mut reader, MAX_HEADER_BYTES).await?;
    let status = parse_status_line(&status_line)?;

    let mut headers = Vec::new();
    let mut header_bytes = status_line.len();
    loop {
        let line = read_line(&mut reader, MAX_HEADER_BYTES).await?;
        header_bytes += line.len();
        if header_bytes > MAX_HEADER_BYTES {
            return Err(HttpError::Malformed("header block too long"));
        }
        let trimmed = trim_line(&line);
        if trimmed.is_empty() {
            break;
        }
        if let Some((name, value)) = trimmed.split_once(':') {
            headers.push((name.trim().to_string(), value.trim().to_string()));
        }
    }

    let body = read_body(&mut reader, &headers, max_bytes).await?;
    Ok(HttpResponse {
        status,
        headers,
        body,
    })
}

fn parse_status_line(line: &[u8]) -> Result<u16, HttpError> {
    let text = String::from_utf8_lossy(line);
    let mut parts = text.split_whitespace();
    let version = parts.next().unwrap_or_default();
    if !version.starts_with("HTTP/") {
        return Err(HttpError::Malformed("status line does not start with HTTP"));
    }
    parts
        .next()
        .and_then(|code| code.parse().ok())
        .ok_or(HttpError::Malformed("could not read status code"))
}

/// `\n` ile biten satırı (sınır aşımına karşı korumalı) okur; EOF'ta eldeki
/// baytlar döner.
async fn read_line<S>(reader: &mut BufReader<&mut S>, cap: usize) -> Result<Vec<u8>, HttpError>
where
    S: AsyncRead + Unpin,
{
    let mut line = Vec::with_capacity(128);
    let mut byte = [0u8; 1];
    loop {
        if line.len() >= cap {
            return Err(HttpError::Malformed("line too long"));
        }
        let read = reader.read(&mut byte).await?;
        if read == 0 {
            return Ok(line);
        }
        line.push(byte[0]);
        if byte[0] == b'\n' {
            return Ok(line);
        }
    }
}

fn trim_line(line: &[u8]) -> &str {
    let end = line
        .iter()
        .rposition(|b| !matches!(b, b'\r' | b'\n'))
        .map(|idx| idx + 1)
        .unwrap_or(0);
    std::str::from_utf8(&line[..end]).unwrap_or("")
}

async fn read_body<S>(
    reader: &mut BufReader<&mut S>,
    headers: &[(String, String)],
    max_bytes: usize,
) -> Result<Vec<u8>, HttpError>
where
    S: AsyncRead + Unpin,
{
    let chunked = headers.iter().any(|(name, value)| {
        name.eq_ignore_ascii_case("transfer-encoding")
            && value.to_ascii_lowercase().contains("chunked")
    });
    if chunked {
        return read_chunked(reader, max_bytes).await;
    }

    if let Some((_, value)) = headers
        .iter()
        .find(|(name, _)| name.eq_ignore_ascii_case("content-length"))
    {
        let len: usize = value
            .trim()
            .parse()
            .map_err(|_| HttpError::Malformed("could not read Content-Length"))?;
        if len > max_bytes {
            return Err(HttpError::TooLarge { limit: max_bytes });
        }
        let mut body = vec![0u8; len];
        reader.read_exact(&mut body).await?;
        return Ok(body);
    }

    // Uzunluk yoksa `Connection: close` ile EOF'a kadar oku.
    let mut body = Vec::new();
    let mut chunk = [0u8; 16 * 1024];
    loop {
        let read = reader.read(&mut chunk).await?;
        if read == 0 {
            return Ok(body);
        }
        if body.len() + read > max_bytes {
            return Err(HttpError::TooLarge { limit: max_bytes });
        }
        body.extend_from_slice(&chunk[..read]);
    }
}

async fn read_chunked<S>(
    reader: &mut BufReader<&mut S>,
    max_bytes: usize,
) -> Result<Vec<u8>, HttpError>
where
    S: AsyncRead + Unpin,
{
    let mut body = Vec::new();
    loop {
        let size_line = read_line(reader, 1024).await?;
        let size_text = trim_line(&size_line);
        // "1a4;ext=..." biçiminde chunk uzantıları atılır.
        let size_hex = size_text.split(';').next().unwrap_or_default().trim();
        let size = usize::from_str_radix(size_hex, 16)
            .map_err(|_| HttpError::Malformed("bozuk chunk boyutu"))?;
        if size == 0 {
            // Trailer satırlarını boş satıra kadar atla.
            loop {
                let trailer = read_line(reader, MAX_HEADER_BYTES).await?;
                if trim_line(&trailer).is_empty() {
                    break;
                }
            }
            return Ok(body);
        }
        if body.len() + size > max_bytes {
            return Err(HttpError::TooLarge { limit: max_bytes });
        }
        let start = body.len();
        body.resize(start + size, 0);
        reader.read_exact(&mut body[start..]).await?;
        // Her chunk'ın sonunda CRLF bulunur.
        let mut crlf = [0u8; 2];
        reader.read_exact(&mut crlf).await?;
        if &crlf != b"\r\n" {
            return Err(HttpError::Malformed("chunk end is not CRLF"));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use tokio::io::{duplex, AsyncWriteExt};

    /// Sahte sunucuya isteği okutup beklenen öneki doğrular, yanıtı basar.
    async fn serve_once(
        server: tokio::io::DuplexStream,
        expected_prefix: &'static str,
        response: &'static str,
    ) {
        let mut server = server;
        let mut request = vec![0u8; expected_prefix.len()];
        server.read_exact(&mut request).await.unwrap();
        assert_eq!(
            String::from_utf8_lossy(&request),
            expected_prefix,
            "client sent an unexpected request"
        );
        server.write_all(response.as_bytes()).await.unwrap();
        server.shutdown().await.unwrap();
    }

    #[test]
    fn url_ayristirma_temel_durumlar() {
        let parsed = parse_url("https://indexer.example/api?t=search&q=a b").unwrap();
        assert!(parsed.https);
        assert_eq!(parsed.host, "indexer.example");
        assert_eq!(parsed.port, 443);
        assert_eq!(parsed.target, "/api?t=search&q=a b");

        let parsed = parse_url("http://indexer.example:8080/api").unwrap();
        assert!(!parsed.https);
        assert_eq!(parsed.port, 8080);
        assert_eq!(parsed.target, "/api");

        let parsed = parse_url("https://indexer.example").unwrap();
        assert_eq!(parsed.target, "/");

        // userinfo taşıyan URL'de kimlik kısmı atılır.
        let parsed = parse_url("https://user:pass@indexer.example/api").unwrap();
        assert_eq!(parsed.host, "indexer.example");
    }

    #[test]
    fn url_ayristirma_hatalari() {
        assert!(matches!(
            parse_url("ftp://x.example/"),
            Err(HttpError::InvalidUrl(_))
        ));
        assert!(matches!(
            parse_url("https:///api"),
            Err(HttpError::InvalidUrl(_))
        ));
        assert!(matches!(
            parse_url("https://x.example:abc/api"),
            Err(HttpError::InvalidUrl(_))
        ));
    }

    #[test]
    fn yonlendirme_cozumleme() {
        let base = parse_url("https://a.example/api?t=get&id=1").unwrap();
        assert_eq!(
            resolve_redirect(&base, "https://b.example/get/2").unwrap(),
            "https://b.example/get/2"
        );
        assert_eq!(
            resolve_redirect(&base, "/dl/2").unwrap(),
            "https://a.example/dl/2"
        );
        assert_eq!(
            resolve_redirect(&base, "nzb/3").unwrap(),
            "https://a.example/nzb/3"
        );

        let base = parse_url("http://a.example:8080/api?t=1").unwrap();
        assert_eq!(
            resolve_redirect(&base, "/get").unwrap(),
            "http://a.example:8080/get"
        );
    }

    #[tokio::test]
    async fn content_length_ile_yanit() {
        let (mut client, server) = duplex(4096);
        let server_task = tokio::spawn(serve_once(
            server,
            "GET /api?t=search HTTP/1.1\r\n",
            "HTTP/1.1 200 OK\r\nContent-Length: 5\r\nX-Test: evet\r\n\r\nhello",
        ));
        let response = exchange(&mut client, "idx.example", "/api?t=search", 1024)
            .await
            .unwrap();
        assert_eq!(response.status, 200);
        assert_eq!(response.header("x-test"), Some("evet"));
        assert_eq!(response.body, b"hello");
        server_task.await.unwrap();
    }

    #[tokio::test]
    async fn chunked_govde_ve_trailer() {
        let (mut client, server) = duplex(4096);
        let server_task = tokio::spawn(serve_once(
            server,
            "GET /feed HTTP/1.1\r\n",
            "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n\
             5\r\nhello\r\n6;ext=x\r\n world\r\n0\r\nX-Trailer: y\r\n\r\n",
        ));
        let response = exchange(&mut client, "idx.example", "/feed", 1024)
            .await
            .unwrap();
        assert_eq!(response.body, b"hello world");
        server_task.await.unwrap();
    }

    #[tokio::test]
    async fn uzunluk_yoksa_eofa_kadar_okunur() {
        let (mut client, server) = duplex(4096);
        let server_task = tokio::spawn(serve_once(
            server,
            "GET /x HTTP/1.1\r\n",
            "HTTP/1.1 200 OK\r\n\r\nkapanana dek govde",
        ));
        let response = exchange(&mut client, "idx.example", "/x", 1024)
            .await
            .unwrap();
        assert_eq!(response.body, "kapanana dek govde".as_bytes());
        server_task.await.unwrap();
    }

    /// Gövde ve ek başlıklarla POST: tam istek metnini ham baytlarla okur ve
    /// Content-Length / ek başlıkların taşındığını doğrular.
    #[tokio::test]
    async fn post_ek_basliklarla_govdeyi_tasir() {
        let _guard = USER_AGENT_TEST_LOCK.lock().await;
        let _reset = ResetUserAgent;
        set_user_agent("Global/1.0").unwrap();
        let (mut client, server) = duplex(4096);
        let server_task = tokio::spawn(async move {
            let mut server = server;
            let mut request = vec![0u8; 8192];
            // Yanıt gelmeden önce istek tamamı yazılır: sonuca kadar oku.
            let mut read = 0;
            loop {
                let n = server.read(&mut request[read..]).await.unwrap();
                if n == 0 {
                    break;
                }
                read += n;
                if request[..read].ends_with(b"{\"a\":1}") {
                    break;
                }
            }
            server
                .write_all(b"HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok")
                .await
                .unwrap();
            server.shutdown().await.unwrap();
            request[..read].to_vec()
        });

        let response = exchange_full(
            &mut client,
            "api.example",
            "/api/v1/login",
            1024,
            "POST",
            &[
                ("Content-Type", "application/json"),
                ("Api-Key", "gizli-anahtar"),
                // Varsayılan User-Agent ezilmeli.
                ("User-Agent", "Zanzibarr v2.4"),
            ],
            br#"{"a":1}"#,
        )
        .await
        .unwrap();
        assert_eq!(response.status, 200);
        let request = server_task.await.unwrap();
        let text = String::from_utf8_lossy(&request);
        assert!(text.starts_with("POST /api/v1/login HTTP/1.1\r\nHost: api.example\r\n"));
        assert!(text.contains("Content-Type: application/json\r\n"));
        assert!(text.contains("Api-Key: gizli-anahtar\r\n"));
        assert!(text.contains("User-Agent: Zanzibarr v2.4\r\n"));
        assert!(!text.contains("User-Agent: Global/1.0\r\n"));
        assert!(!text.contains("User-Agent: zanzibarr/1.1"));
        assert!(text.contains("Content-Length: 7\r\n"));
        assert!(text.ends_with("\r\n\r\n{\"a\":1}"));
        // Varsayılan başlıklar (Accept-Encoding) korunur.
        assert!(text.contains("Accept-Encoding: identity\r\n"));
    }

    static USER_AGENT_TEST_LOCK: tokio::sync::Mutex<()> =
        tokio::sync::Mutex::const_new(());

    struct ResetUserAgent;
    impl Drop for ResetUserAgent {
        fn drop(&mut self) {
            set_user_agent("").unwrap();
        }
    }

    #[tokio::test]
    async fn ozel_user_agent_uygulanir_ve_sifirlanir() {
        let _guard = USER_AGENT_TEST_LOCK.lock().await;
        let _reset = ResetUserAgent;
        set_user_agent("ExamplePlayer/4.2 (TV)").unwrap();

        let (mut client, server) = duplex(4096);
        let server_task = tokio::spawn(async move {
            let mut server = server;
            let mut request = Vec::new();
            let mut buffer = [0u8; 1024];
            loop {
                let read = server.read(&mut buffer).await.unwrap();
                if read == 0 {
                    break;
                }
                request.extend_from_slice(&buffer[..read]);
                if request.ends_with(b"\r\n\r\n") {
                    break;
                }
            }
            server
                .write_all(b"HTTP/1.1 200 OK\r\nContent-Length: 0\r\n\r\n")
                .await
                .unwrap();
            server.shutdown().await.unwrap();
            request
        });
        exchange(&mut client, "idx.example", "/api", 1024)
            .await
            .unwrap();
        let request = String::from_utf8_lossy(&server_task.await.unwrap()).into_owned();
        assert!(request.contains("User-Agent: ExamplePlayer/4.2 (TV)\r\n"));

        set_user_agent("").unwrap();
        assert_eq!(user_agent(), DEFAULT_USER_AGENT);
    }

    #[test]
    fn gecersiz_user_agent_reddedilir() {
        assert!(set_user_agent(&"x".repeat(201)).is_err());
        assert!(set_user_agent("bad\r\nInjected: yes").is_err());
        assert!(set_user_agent("bad\u{7f}").is_err());
        assert!(set_user_agent("Zanzibarr-ü").is_err());
    }

    #[tokio::test]
    async fn boyut_siniri_content_length_ile() {
        let (mut client, server) = duplex(4096);
        let server_task = tokio::spawn(serve_once(
            server,
            "GET /big HTTP/1.1\r\n",
            "HTTP/1.1 200 OK\r\nContent-Length: 999\r\n\r\n",
        ));
        let result = exchange(&mut client, "idx.example", "/big", 100).await;
        assert!(matches!(result, Err(HttpError::TooLarge { limit: 100 })));
        server_task.await.unwrap();
    }

    #[tokio::test]
    async fn bozuk_durum_satiri_reddedilir() {
        let (mut client, server) = duplex(4096);
        let server_task = tokio::spawn(serve_once(
            server,
            "GET /x HTTP/1.1\r\n",
            "MERHABA bu bir http yaniti degil\r\n\r\n",
        ));
        let result = exchange(&mut client, "idx.example", "/x", 100).await;
        assert!(matches!(result, Err(HttpError::Malformed(_))));
        server_task.await.unwrap();
    }

    /// Yerel geri çevrim üzerinde 301 → 200 zinciri; dış ağ gerektirmez.
    #[tokio::test]
    async fn yonlendirme_zinciri_yerel_sunucuda() {
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let port = listener.local_addr().unwrap().port();
        let server = tokio::spawn(async move {
            // 1. istek: 301 döndür.
            let (mut conn, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 512];
            let _ = conn.read(&mut buf).await.unwrap();
            conn.write_all(
                b"HTTP/1.1 301 Moved\r\nLocation: /son\r\nContent-Length: 0\r\n\r\n",
            )
            .await
            .unwrap();
            // 2. istek: 200 döndür.
            let (mut conn, _) = listener.accept().await.unwrap();
            let _ = conn.read(&mut buf).await.unwrap();
            conn.write_all(b"HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok")
                .await
                .unwrap();
        });

        let url = format!("http://127.0.0.1:{port}/basla");
        let response = http_get(&url, 1024, Duration::from_secs(5)).await.unwrap();
        assert_eq!(response.status, 200);
        assert_eq!(response.body, b"ok");
        server.await.unwrap();
    }

    /// POST'a 302 gelirse izleyen istek tarayıcı kuralıyla GET'e düşer ve
    /// gövde atılır (RFC 7231).
    #[tokio::test]
    async fn post_yonlendirmesi_istegi_gete_dusurur() {
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let port = listener.local_addr().unwrap().port();
        let server = tokio::spawn(async move {
            // 1. istek: POST /gonder + gövde → 302.
            let (mut conn, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 512];
            let _ = conn.read(&mut buf).await.unwrap();
            conn.write_all(
                b"HTTP/1.1 302 Found\r\nLocation: /son\r\nContent-Length: 0\r\n\r\n",
            )
            .await
            .unwrap();
            // 2. istek: GET olmalı, gövde taşımamalı.
            let (mut conn, _) = listener.accept().await.unwrap();
            let mut request = [0u8; 512];
            let n = conn.read(&mut request).await.unwrap();
            let text = String::from_utf8_lossy(&request[..n]).into_owned();
            conn.write_all(b"HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok")
                .await
                .unwrap();
            text
        });

        let url = format!("http://127.0.0.1:{port}/gonder");
        let response = http_request(
            "POST",
            &url,
            &[("Content-Type", "application/json")],
            br#"{"x":1}"#,
            1024,
            Duration::from_secs(5),
        )
        .await
        .unwrap();
        assert_eq!(response.status, 200);
        let second = server.await.unwrap();
        assert!(second.starts_with("GET /son HTTP/1.1\r\n"), "ikinci istek GET olmalı: {second}");
        assert!(!second.contains("{\"x\":1}"), "gövdeler yeniden gönderilmemeli");
    }

    #[tokio::test]
    async fn sonsuz_yonlendirme_siniri() {
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let port = listener.local_addr().unwrap().port();
        let server = tokio::spawn(async move {
            loop {
                let Ok((mut conn, _)) = listener.accept().await else {
                    break;
                };
                tokio::spawn(async move {
                    let mut buf = [0u8; 512];
                    let _ = conn.read(&mut buf).await.unwrap();
                    let _ = conn
                        .write_all(
                            b"HTTP/1.1 302 Found\r\nLocation: /tekrar\r\nContent-Length: 0\r\n\r\n",
                        )
                        .await;
                });
            }
        });

        let url = format!("http://127.0.0.1:{port}/basla");
        let result = http_get(&url, 1024, Duration::from_secs(10)).await;
        assert!(matches!(result, Err(HttpError::TooManyRedirects)));
        server.abort();
    }
}
