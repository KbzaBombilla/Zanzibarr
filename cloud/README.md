# Marea Cloud Library — private R2

For files and content you own or are authorized to access and transfer. No public bucket and no administrative credentials in the app.

## 1. Cloudflare dashboard

Create an R2 Standard bucket called marea-library. Keep public development URL and public custom domains disabled. Create a bucket-scoped Object Read & Write R2 API token for the PC publisher only. Keep the S3 Access Key ID and Secret Access Key private. Copy the HTTPS S3 endpoint.

## 2. Deploy the read-only Worker

Install Node.js, then in cloud/r2-worker run:
    npx wrangler login
    npx wrangler deploy
    npx wrangler secret put READ_TOKEN

Generate the token locally with:
    python -c "import secrets; print(secrets.token_urlsafe(32))"

Do not commit the token, don't paste it into chat. The deploy command shows the HTTPS Worker URL. If your bucket has another name, change wrangler.toml before deployment. Worker exposes GET only and validates the token before contacting R2. The token grants access to the whole private library; rotate it if a device is lost.

## 3. Publish from Windows or macOS

Install Python and boto3:
    python -m pip install boto3

Configure AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY, and AWS_ENDPOINT_URL locally through environment variables or a dedicated AWS profile. Never commit secrets; do not put them in the mobile app.

Run a dry run:
    python cloud/publish_library.py "C:\Your\NZB"

Then publish:
    python cloud/publish_library.py "C:\Your\NZB" --publish

Re-run after adding/removing authorized files. The script uploads missing immutable objects (NZB + optional manifest), publishes the catalog only after all objects succeed, and never deletes old objects automatically. Do not edit the source directory during a publish. Remove unused remote objects manually after reviewing a backup; the catalog itself reflects deletions on the next publish. Failed uploads may leave unreferenced objects.

The app fetches only the catalog when refreshing; it does not scan the bucket or download the whole collection. A requested file and its manifest are verified by SHA-256 and cached locally on playback. Files played remain cached in this initial version; disconnect hides the cloud catalog but does not erase the cache. Local/cloud exact duplicate detection is not yet unified; existing TMDB grouping still applies. Maximum file size 32 MiB, catalog 16 MiB, 50,000 entries.

## 4. In Marea

Settings > Manage NZB library > Cloud library. Enter the Worker URL and read token. Tap Connect and refresh. Each other device uses the same URL/token and its own provider configuration. Use Refresh library to check the remote catalog (ETag conditional GET); on a network failure the previous index is retained. Local files continue to work.

This is a manual-sync MVP: no background polling of R2, no automatic publisher, no shared viewing history, no multi-user access management and no cloud writes from mobile. The Worker has its own request limits and R2 charges may apply above free allowances.
