// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Italian (`it`).
class AppLocalizationsIt extends AppLocalizations {
  AppLocalizationsIt([String locale = 'it']) : super(locale);

  @override
  String get appTitle => 'Zanzibarr';

  @override
  String get settingsTitle => 'Impostazioni';

  @override
  String get appSectionTitle => 'Applicazione';

  @override
  String get appSectionSubtitle =>
      'Le preferenze di lingua e aspetto vengono salvate su questo dispositivo.';

  @override
  String get playbackSectionTitle => 'Playback';

  @override
  String get playbackSectionSubtitle =>
      'App-wide defaults for new titles. A title\'s own settings take priority. On TV, text fields open the keyboard only with OK.';

  @override
  String get playbackLowMemoryTitle => 'Low memory mode';

  @override
  String get playbackLowMemorySubtitle =>
      'For 2 GB devices: caps streaming at 2 connections, shrinks segment caches and buffers, and disables thumbnails.';

  @override
  String get languageLabel => 'Lingua';

  @override
  String get themeLabel => 'Aspetto';

  @override
  String get themeDark => 'Scuro';

  @override
  String get themeLight => 'Chiaro';

  @override
  String get advancedSettings => 'Impostazioni avanzate';

  @override
  String get openInNewTab => 'Open in new tab';

  @override
  String get closeTabTooltip => 'Close tab';

  @override
  String get openInBrowser => 'Open in browser';

  @override
  String get browserOpened =>
      'Opened in browser. Local playback is paused; codec support depends on the browser.';

  @override
  String browserOpenFailed(String error) {
    return 'Could not open the browser: $error';
  }

  @override
  String get openExternalPlayer => 'Open in external player';

  @override
  String get externalPlayerOpened =>
      'Opened in external player. Local playback is paused.';

  @override
  String externalPlayerOpenFailed(String error) {
    return 'Could not open external player: $error';
  }

  @override
  String get sharpeningLabel => 'Sharpening';

  @override
  String get frameInterpolationLabel => 'Frame interpolation';

  @override
  String get play => 'Riproduci';

  @override
  String get pause => 'Pausa';

  @override
  String get selectNzbAndPlay => 'Seleziona NZB e riproduci';

  @override
  String get selectNzbHint => 'Apri un file .nzb dal file system';

  @override
  String get searchIndexerCard => 'Search the indexer';

  @override
  String get searchIndexerCardHint => 'Find releases on a Newznab indexer';

  @override
  String get searchTitle => 'Search';

  @override
  String get searchHint => 'Release name…';

  @override
  String get searchTooltip => 'Search';

  @override
  String get searchClearTooltip => 'Clear';

  @override
  String get searchNoResults => 'No results found';

  @override
  String get searchEmptyHint => 'Type a release name to search your indexer.';

  @override
  String searchResultsTotal(int count) {
    return '$count results';
  }

  @override
  String searchDownloadFailed(String error) {
    return 'Could not download the NZB: $error';
  }

  @override
  String get indexerMissingHint =>
      'Set up the indexer URL and API key in settings first.';

  @override
  String get goToIndexerSettings => 'Open settings';

  @override
  String get engineStarting =>
      'Preparazione del motore di riproduzione locale…';

  @override
  String get engineStartFailed =>
      'Impossibile avviare il motore di riproduzione locale';

  @override
  String get engineStartFailedHint =>
      'Controlla i file del motore e l\'installazione dell\'app, quindi riprova.';

  @override
  String get retry => 'Riprova';

  @override
  String errorOpenNzb(String error) {
    return 'Impossibile aprire il file NZB: $error';
  }

  @override
  String get providerSettingsTooltip => 'Impostazioni provider';

  @override
  String get backTooltip => 'Indietro';

  @override
  String get providerTitle => 'Provider';

  @override
  String get nntpSectionTitle => 'Connessione NNTP';

  @override
  String get nntpSectionSubtitle =>
      'I dati vengono salvati solo nel portachiavi sicuro di questo dispositivo.';

  @override
  String get serverAddressLabel => 'Indirizzo del server';

  @override
  String get portLabel => 'Porta';

  @override
  String get connectionLimitLabel => 'Limite di connessioni';

  @override
  String get connectionLimitHint => 'Limite del piano';

  @override
  String get usernameLabel => 'Nome utente';

  @override
  String get passwordLabel => 'Password';

  @override
  String get passwordShowTooltip => 'Mostra password';

  @override
  String get passwordHideTooltip => 'Nascondi password';

  @override
  String get saveSecurelyLabel => 'Salva in modo sicuro';

  @override
  String get savingLabel => 'Salvataggio…';

  @override
  String get settingsSaved => 'Impostazioni salvate nell\'archivio sicuro.';

  @override
  String settingsSaveFailed(String error) {
    return 'Impossibile salvare: $error';
  }

  @override
  String get secureStorageUnavailable =>
      'Impossibile accedere all\'archivio sicuro';

  @override
  String get connectionLimitWarning =>
      'Impostare un limite di connessioni superiore a quello del piano del provider può causare un errore «troppe connessioni».';

  @override
  String get indexerSectionTitle => 'Indexer (Newznab)';

  @override
  String get indexerSectionSubtitle =>
      'Search a Newznab-compatible indexer; the API key is stored in this device\'s secure keychain. Leave the URL empty to disable the indexer.';

  @override
  String get indexerUrlLabel => 'Indexer URL';

  @override
  String get indexerUrlInvalid =>
      'Enter a valid URL starting with http:// or https://';

  @override
  String get indexerApiKeyLabel => 'API key';

  @override
  String get indexerSaveLabel => 'Save indexer';

  @override
  String get indexerTestButton => 'Test connection';

  @override
  String indexerTestSuccess(String name) {
    return 'Connected: $name';
  }

  @override
  String indexerTestFailed(String error) {
    return 'Connection failed: $error';
  }

  @override
  String validationRequired(String field) {
    return '$field è obbligatorio';
  }

  @override
  String validationIntegerRange(String field, int min, int max) {
    return '$field deve essere compreso tra $min e $max';
  }

  @override
  String get validationHostNoProtocol =>
      'Inserisci solo il nome del server, senza protocollo né porta';

  @override
  String get validationHostInvalid => 'Inserisci un nome di server valido';

  @override
  String get closePlayer => 'Chiudi lettore';

  @override
  String get fullscreen => 'Schermo intero';

  @override
  String get subtitleControlsTooltip => 'Controlli sottotitoli su schermo';

  @override
  String get miniPlayer => 'Mini player';

  @override
  String get exitMiniPlayer => 'Esci dal mini player';

  @override
  String get previousFrame => 'Fotogramma precedente';

  @override
  String get nextFrame => 'Fotogramma successivo';

  @override
  String get playbackSpeedTooltip => 'Velocità di riproduzione';

  @override
  String get audioTrack => 'Traccia audio';

  @override
  String get subtitleTrack => 'Traccia sottotitoli';

  @override
  String get muteTooltip => 'Disattiva audio';

  @override
  String get unmuteTooltip => 'Attiva audio';

  @override
  String get loadFromFile => 'Carica da file…';

  @override
  String get auto => 'Auto';

  @override
  String get off => 'Off';

  @override
  String get subtitleDecreaseTooltip => 'Riduci dimensione sottotitoli';

  @override
  String get continueWatching => 'Continua a guardare';

  @override
  String get videoFitCover => 'Riempi schermo';

  @override
  String get videoFitContain => 'Adatta allo schermo';

  @override
  String get updateAvailable => 'Aggiornamento disponibile';

  @override
  String get updateNow => 'Aggiorna ora';

  @override
  String get updateLater => 'Più tardi';

  @override
  String get updateSkip => 'Salta questa versione';

  @override
  String get updateDownloading => 'Download dell\'aggiornamento…';

  @override
  String get updateOpenPage => 'Apri la pagina di download';

  @override
  String updateFailed(String error) {
    return 'Aggiornamento non riuscito: $error';
  }

  @override
  String get historyRemoveTooltip => 'Rimuovi dalla cronologia';

  @override
  String historyRemaining(String time) {
    return 'Mancano $time';
  }

  @override
  String get subtitleColor => 'Colore dei sottotitoli';

  @override
  String get subtitleIncreaseTooltip => 'Aumenta dimensione sottotitoli';

  @override
  String get subtitleMoveUpTooltip => 'Sposta i sottotitoli in alto';

  @override
  String get subtitleMoveDownTooltip => 'Sposta i sottotitoli in basso';

  @override
  String get subtitleEarlierTooltip => 'Anticipa i sottotitoli di 0,1 secondi';

  @override
  String get subtitleLaterTooltip => 'Ritarda i sottotitoli di 0,1 secondi';

  @override
  String get closeSubtitleControlsTooltip => 'Chiudi controlli sottotitoli';

  @override
  String get smartCanvasAreaLabel => 'Area di ritaglio Smart Canvas';

  @override
  String get smartCanvasSemanticsHint =>
      'Tocca due volte per applicare. Premi Esc per annullare.';

  @override
  String get smartCanvasHintText => 'Doppio tocco: applica · Esc: annulla';

  @override
  String get cropHandleTopLeft => 'Maniglia di ritaglio in alto a sinistra';

  @override
  String get cropHandleTopRight => 'Maniglia di ritaglio in alto a destra';

  @override
  String get cropHandleBottomLeft => 'Maniglia di ritaglio in basso a sinistra';

  @override
  String get cropHandleBottomRight => 'Maniglia di ritaglio in basso a destra';

  @override
  String get statusPreparing => 'Preparazione…';

  @override
  String get engineBadgePreparing => 'Preparazione di libmpv nativo…';

  @override
  String get errorProviderSettingsMissing =>
      'Le impostazioni del provider sono incomplete. Inserisci prima i tuoi dati nella schermata delle impostazioni.';

  @override
  String get statusConnecting =>
      'Connessione e recupero del primo segmento (analisi del layout)…';

  @override
  String statusReadingVideoStructure(String filename) {
    return 'Lettura della struttura del video: $filename';
  }

  @override
  String get statusPreparingCompressed =>
      'Compressed archive — decoding sequentially, the first open may take a while…';

  @override
  String get repairButton => 'Repair with PAR2';

  @override
  String get repairCancelButton => 'Cancel repair';

  @override
  String get repairPhaseLoading => 'Loading PAR2 index…';

  @override
  String get repairPhaseVerifying =>
      'Verifying slices (full pass over the set)…';

  @override
  String get repairPhaseSolving => 'Solving the recovery matrix…';

  @override
  String get repairPhaseRepairing => 'Rebuilding damaged slices…';

  @override
  String get repairPhaseWriting => 'Writing the repair overlay…';

  @override
  String get repairPhaseDone => 'Repair complete';

  @override
  String repairSuccess(int count) {
    return 'Repair complete: $count slices rebuilt. Reopening…';
  }

  @override
  String get repairClean =>
      'Verification finished — no damage found in this release.';

  @override
  String repairFailed(String error) {
    return 'Repair failed: $error';
  }

  @override
  String statusBuffering(String filename) {
    return 'Buffering: $filename';
  }

  @override
  String statusPlaying(String filename) {
    return 'Riproduzione: $filename';
  }

  @override
  String statusWaitingTracks(String filename) {
    return 'In attesa delle tracce video: $filename';
  }

  @override
  String bufferingPercent(String percent) {
    return ' $percent%';
  }

  @override
  String statusStartingVideo(String progress, String filename) {
    return 'Avvio del video$progress: $filename';
  }

  @override
  String errorStreamStartTimeout(int seconds) {
    return 'Lo stream Usenet non è stato avviato entro $seconds secondi. La connessione al provider, il primo segmento o il contenuto NZB potrebbero non rispondere.';
  }

  @override
  String errorVideoDetectTimeout(int seconds) {
    return 'Il video non è stato riconosciuto entro $seconds secondi. L\'NZB potrebbe contenere un archivio in più parti/PAR2 invece di un video diretto, un segmento potrebbe mancare o lo stream potrebbe essere illeggibile.';
  }

  @override
  String get engineBadgeDiskCacheOff => 'cache su disco disattivata';

  @override
  String get engineBadgeSdrSafePath => 'percorso sicuro SDR';

  @override
  String errorControlFailed(String error) {
    return 'Impossibile applicare il controllo: $error';
  }

  @override
  String errorZoomFailed(String error) {
    return 'Impossibile applicare lo zoom: $error';
  }

  @override
  String get errorPipUnavailable =>
      'Picture-in-Picture non è disponibile su questa piattaforma.';

  @override
  String get fileTypeSubtitles => 'Sottotitoli';

  @override
  String get fileTypeAudioFiles => 'File audio';

  @override
  String seekBackSeconds(int seconds) {
    return 'Indietro di $seconds secondi';
  }

  @override
  String seekForwardSeconds(int seconds) {
    return 'Avanti di $seconds secondi';
  }

  @override
  String get cancelCanvasEditing => 'Annulla modifica del canvas';

  @override
  String get resetCanvas => 'Reimposta canvas';

  @override
  String get subtitleControls => 'Controlli sottotitoli';

  @override
  String get loopSetA => 'Imposta punto A';

  @override
  String get loopSetB => 'Imposta punto B';

  @override
  String get loopClear => 'Cancella loop A–B';

  @override
  String get tuningMenuItem => 'Impostazioni video e audio…';

  @override
  String get tuningDialogTitle => 'Video e audio';

  @override
  String get closeTooltip => 'Chiudi';

  @override
  String get videoPresetLabel => 'Preset video';

  @override
  String get presetNatural => 'Naturale';

  @override
  String get presetCinema => 'Cinema';

  @override
  String get presetVivid => 'Vivace';

  @override
  String get gpuScalingLabel => 'Ridimensionamento GPU';

  @override
  String get presetLowPower => 'Risparmio energetico';

  @override
  String get presetBalanced => 'Bilanciato';

  @override
  String get presetQuality => 'Qualità';

  @override
  String get audioPresetLabel => 'Preset audio';

  @override
  String get presetDialogue => 'Dialoghi';

  @override
  String get presetNight => 'Notte';

  @override
  String get seekStepLabel => 'Passo di ricerca';

  @override
  String get periodicInfoLabel => 'Info periodiche';

  @override
  String get secondsUnitShort => 's';

  @override
  String get audioSyncLabel => 'Sincronizzazione audio';

  @override
  String get audioEarlierTooltip => 'Anticipa l\'audio di 0,1 s';

  @override
  String get audioLaterTooltip => 'Ritarda l\'audio di 0,1 s';

  @override
  String get decodingLabel => 'Decodifica';

  @override
  String get decodingHardware => 'Hardware';

  @override
  String get decodingSoftware => 'Software';

  @override
  String get compatibilityPlaybackLabel => 'Compatibility playback';

  @override
  String get compatibilityPlaybackHint =>
      'For black or incorrect video. Uses software decoding and SDR, and disables HDR/Dolby Vision output and video/DV filters. CPU use may increase; Dolby Vision colors may be inaccurate.';

  @override
  String get dynamicRangeLabel => 'Gamma dinamica';

  @override
  String get hdrInfoText =>
      'È possibile selezionare solo i formati presenti nel contenuto; gli altri sono disattivati. Quando è selezionato SDR, ai contenuti HDR viene applicata la mappatura dei toni su bt.709 (BT.2390 + peak detect). HDR10+ è disattivato perché libmpv non riesce a rilevare i suoi metadati dinamici; Dolby Vision è supportato sui profili che includono un livello base HDR10.';

  @override
  String get doneLabel => 'Fine';

  @override
  String get videoPreparing => 'Preparazione del video…';

  @override
  String get dvReshapeApplying =>
      'Applicazione della correzione colore Dolby Vision…';

  @override
  String get dvReshapeActiveHw =>
      'Correzione colore Dolby Vision attiva (decodifica hardware)';

  @override
  String get dvReshapeActiveSw =>
      'Correzione colore Dolby Vision attiva (decodifica software)';

  @override
  String get dvReshapeFailed =>
      'Impossibile avviare la correzione colore Dolby Vision su questo dispositivo. Tocca per i dettagli.';

  @override
  String get dvReshapeFailedShort =>
      'Impossibile avviare la correzione colore Dolby Vision — dettagli nelle impostazioni avanzate.';

  @override
  String get dvReshapeDiagnosticsTitle => 'Diagnostica della correzione DV';

  @override
  String get dvReshapeDiagnosticsEmpty =>
      'Nessuna riga di log del motore catturata per il filtro.';

  @override
  String get errFormatNotRecognized =>
      'Impossibile riconoscere il formato del media. L\'NZB potrebbe contenere un archivio o dati di recupero PAR2 anziché un video diretto.';

  @override
  String get errLocalStreamUnreadable =>
      'Impossibile leggere lo stream video locale. Potrebbe mancare un segmento Usenet o la connessione è caduta.';

  @override
  String get errDecoderFailed =>
      'Il decodificatore video o audio non è riuscito ad aprire lo stream.';

  @override
  String get errPlayerGeneric =>
      'Il lettore non è riuscito ad aprire lo stream.';

  @override
  String get errNoMpvDetail => 'libmpv non ha fornito dettagli.';

  @override
  String get errNoEngineDetail =>
      'Il motore di streaming non ha fornito dettagli.';

  @override
  String technicalDetail(String detail) {
    return 'Dettaglio tecnico: $detail';
  }

  @override
  String get errProviderConnectionLimit =>
      'È stato raggiunto il limite di connessioni simultanee del provider Usenet. Chiudi le altre sessioni attive o attendi un momento e riprova. Se persiste, riduci il numero di connessioni nell\'app al limite del tuo piano.';

  @override
  String get errAuthFailed =>
      'Autenticazione Usenet non riuscita. Controlla nome utente e password nelle impostazioni del provider.';

  @override
  String get errRarEncrypted =>
      'L\'archivio RAR è cifrato. Le release RAR protette da password non sono supportate; scegli una release impacchettata non cifrata (STORE).';

  @override
  String get err7zPassword =>
      'La password dell\'archivio 7z manca o non è valida. Scegli l\'NZB che porta la password nei suoi metadati.';

  @override
  String get errArchiveCompressed =>
      'Questo archivio è compresso. La riproduzione istantanea richiede una release impacchettata non compressa (COPY/STORE, 7z/RAR).';

  @override
  String get errArchiveSolid =>
      'Questo archivio è solido. La ricerca casuale richiede una release impacchettata come STORE non solido.';

  @override
  String get errRar4 =>
      'Questo archivio RAR usa il vecchio formato RAR4 (o precedente). Solo le release RAR5 STORE sono riproducibili.';

  @override
  String get errSplitArchiveBroken =>
      'L\'archivio multiparte (7z/RAR) è incompleto o corrotto. Scegli un NZB completo che includa tutti i volumi e i segmenti.';

  @override
  String get errMissingSegments =>
      'L\'NZB è incompleto o corrotto: non tutti i segmenti Usenet necessari sono stati trovati. Scegli un altro NZB completo per questa release.';

  @override
  String get errConnectionFailed =>
      'Impossibile connettersi al provider Usenet. Controlla la connessione internet, l\'indirizzo del server, la porta e la raggiungibilità del provider.';

  @override
  String get errNzbUnreadable =>
      'Il file NZB non può essere letto o è corrotto. Scegli un file NZB valido e completo.';

  @override
  String get errArchiveNotPlayable =>
      'L\'archivio (7z/RAR) dentro l\'NZB non è riproducibile o la sua struttura è corrotta. Scegli una release STORE completa.';

  @override
  String get errNoPlayableMedia =>
      'Nell\'NZB non è stato trovato alcuno stream video supportato. Scegli una release con media diretti o un archivio STORE supportato.';

  @override
  String get errStreamStartupGeneric =>
      'Impossibile avviare lo stream. Controlla il contenuto dell\'NZB e la connessione del provider.';

  @override
  String get castTooltip => 'Cast to TV';

  @override
  String get castDialogTitle => 'Cast to device';

  @override
  String get castSearching => 'Searching for devices…';

  @override
  String get castNoDevices => 'No cast devices found on your network.';

  @override
  String get castUnavailable => 'Casting is unavailable for this stream';

  @override
  String get castConnecting => 'Connecting…';

  @override
  String castPlayingOn(String device) {
    return 'Playing on $device';
  }

  @override
  String get castDisconnect => 'Disconnect';

  @override
  String castFailed(String error) {
    return 'Casting failed: $error';
  }

  @override
  String get subtitleFont => 'Subtitle font';

  @override
  String get entryPickerTitle => 'Choose what to play';

  @override
  String get entryPickerSubtitle =>
      'This NZB contains multiple videos — pick one to start streaming.';

  @override
  String get entryKindDirect => 'Video';

  @override
  String get entryKindArchive => 'Archive';

  @override
  String entryParts(int count) {
    return '$count parts';
  }

  @override
  String get upNextTitle => 'Up next';

  @override
  String upNextStarting(Object seconds) {
    return 'Starting in ${seconds}s';
  }

  @override
  String get upNextPlayNow => 'Play now';

  @override
  String get upNextFinish => 'Finish episode';

  @override
  String get upNextClearQueue => 'Clear queue';

  @override
  String get entryWatchedTooltip => 'Watched';

  @override
  String get searchHealthGood => 'Good';

  @override
  String get searchHealthRepairable => 'Repairable';

  @override
  String get searchHealthRisky => 'Risky';

  @override
  String get searchHealthMissing => 'Incomplete';

  @override
  String searchHealthSampled(int missing, int sampled) {
    return '$missing of $sampled sampled articles missing';
  }

  @override
  String searchHealthPar2Blocks(int count) {
    return '$count PAR2 recovery blocks available';
  }

  @override
  String get searchHealthNoPar2 => 'No PAR2 repair data in this post';

  @override
  String get searchHealthMissingVolumes =>
      'Some archive volumes are missing from the NZB';

  @override
  String get subtitleSearchTooltip => 'Search subtitles online';

  @override
  String get subtitleSearchTitle => 'OpenSubtitles';

  @override
  String get subtitleSearching => 'Searching…';

  @override
  String get subtitleSearchNoResults => 'No subtitles found for this release.';

  @override
  String get subtitleSearchPickLanguage => 'Pick at least one language.';

  @override
  String get subtitleSearchFailed => 'Subtitle search failed.';

  @override
  String get subtitleSearchMatch => 'Exact file match';

  @override
  String subtitleSearchDownloads(int count) {
    return '$count downloads';
  }

  @override
  String get subtitleSearchMissingSettings =>
      'Add your OpenSubtitles API key in Settings to search subtitles.';

  @override
  String get subtitleSearchClose => 'Close';

  @override
  String get settingsOsSectionTitle => 'OpenSubtitles';

  @override
  String get settingsOsSectionSubtitle =>
      'Optional — brings automatic online subtitle search (OpenSubtitles) to the player. Create a free account and an API key under Profile → API consumers on opensubtitles.com. Signing in raises the daily download limit.';

  @override
  String get settingsOsUrlLabel => 'API base URL';

  @override
  String get settingsOsApiKeyLabel => 'OpenSubtitles API key';

  @override
  String get settingsOsUsernameLabel => 'Username (optional)';

  @override
  String get settingsOsPasswordLabel => 'Password (optional)';

  @override
  String get settingsOsSaveLabel => 'Save subtitle settings';

  @override
  String get saveSearchTooltip => 'Save search';

  @override
  String get removeSavedSearchTooltip => 'Remove saved search';

  @override
  String get searchClearRecentTooltip => 'Clear recent searches';

  @override
  String get searchRecentTitle => 'Recent searches';

  @override
  String get searchSavedTitle => 'Saved searches';

  @override
  String get settingsAccountLabel => 'Account';

  @override
  String get settingsAccountNameLabel => 'Account name';

  @override
  String get settingsAccountNew => '＋ New account…';

  @override
  String get settingsAccountSaveHint =>
      'The account you save becomes the account used for streaming.';

  @override
  String get settingsAccountDeleteTooltip => 'Delete account';

  @override
  String get settingsAccountDeleteTitle => 'Delete account?';

  @override
  String get settingsAccountDeleteBody =>
      'This account will be removed from the list. Other accounts are not affected.';

  @override
  String get settingsAccountDeleteConfirm => 'Delete';

  @override
  String get settingsAccountDeleteCancel => 'Cancel';

  @override
  String get settingsIndexerAccountLabel => 'Indexer';

  @override
  String get settingsIndexerNameLabel => 'Indexer name';

  @override
  String get settingsIndexerNew => '＋ New indexer…';

  @override
  String get settingsIndexerJoinLabel => 'Join searches';

  @override
  String get settingsIndexerJoinHint =>
      'Searches query every enabled indexer in parallel and merge the results.';

  @override
  String get settingsIndexerProxyHint =>
      'Prowlarr / NZBHydra2: add their Newznab-compatible API URL (e.g. http://prowlarr:9696/prowlarr/1/api or http://hydra:5075/api) with the app API key.';

  @override
  String get settingsWebSectionTitle => 'Settings from web (phone / PC)';

  @override
  String get settingsWebSectionSubtitle => 'Start the server only when needed, then open this address in a browser on the same trusted network to edit provider, indexer, subtitle, metadata and HTTP settings without using the TV keyboard. The server stays off until you start it from Settings.';

  @override
  String get settingsWebHint => 'This address contains its own 130-bit access token and changes only when secure storage is cleared. The connection uses unencrypted HTTP: use it only on a trusted local network, and stop the server when finished.';

  @override
  String get settingsWebUnavailable => 'The web settings server is not running on this device.';

  @override
  String get settingsWebRetry => 'Start server';

  @override
  String get settingsWebStop => 'Stop server';

  @override
  String get settingsHttpSectionTitle => 'HTTP requests';

  @override
  String get settingsHttpSectionSubtitle => 'Set an optional custom User-Agent for indexers, Easynews, metadata and updates. OpenSubtitles keeps its required identifier; NNTP is unaffected.';

  @override
  String get settingsHttpUserAgentLabel => 'Custom User-Agent';

  @override
  String get settingsHttpUserAgentHint => 'Blank = default · visible ASCII only · maximum 200 characters';

  @override
  String get settingsHttpSaveLabel => 'Save User-Agent';

  @override
  String get settingsMetadataSectionTitle => 'Metadata (TMDB + OMDb)';

  @override
  String get settingsMetadataSectionSubtitle =>
      'Show posters, ratings and genres on search results. Keys are stored only in this device\'s secure storage.';

  @override
  String get settingsMetadataTmdbLabel => 'TMDB API key';

  @override
  String get settingsMetadataOmdbLabel => 'OMDb API key (optional)';

  @override
  String get settingsMetadataEnabledLabel => 'Enable metadata';

  @override
  String get settingsMetadataSaveLabel => 'Save metadata settings';

  @override
  String get metadataDetailsTooltip => 'Details';

  @override
  String get metadataOverviewTitle => 'Overview';

  @override
  String get metadataDirectorLabel => 'Director';

  @override
  String get metadataCastLabel => 'Cast';

  @override
  String get metadataRuntimeLabel => 'Runtime';

  @override
  String get metadataMinutesShort => 'min';

  @override
  String get catalogTitle => 'Catalog';

  @override
  String get catalogCardTitle => 'Catalog';

  @override
  String get catalogCardHint =>
      'Browse TMDB, track movies and series, and jump straight into an indexer search.';

  @override
  String get catalogMoviesTab => 'Movies';

  @override
  String get catalogSeriesTab => 'Series';

  @override
  String get catalogLibraryTab => 'Library';

  @override
  String get catalogSearchHint => 'Search TMDB…';

  @override
  String get catalogNeedsKey =>
      'Add a TMDB API key in Settings to browse the catalog.';

  @override
  String get catalogOpenSettings => 'Open settings';

  @override
  String get catalogEmpty => 'Nothing to show here.';

  @override
  String get catalogShelfTrending => 'Trending this week';

  @override
  String get catalogShelfPopular => 'Popular';

  @override
  String get catalogShelfTopRated => 'Top rated';

  @override
  String get catalogShelfNowPlaying => 'In theatres';

  @override
  String get catalogShelfUpcoming => 'Upcoming';

  @override
  String get catalogShelfAiringToday => 'Airing today';

  @override
  String get catalogShelfOnTheAir => 'On the air';

  @override
  String get catalogSearchIndexerTooltip => 'Search the indexer';

  @override
  String get catalogTrackLabel => 'Track';

  @override
  String get catalogUntrackLabel => 'Untrack';

  @override
  String get catalogWatchedLabel => 'Watched';

  @override
  String get catalogUnwatchedLabel => 'Not watched';

  @override
  String get catalogSeasonsTitle => 'Seasons';

  @override
  String get catalogOriginalTitleLabel => 'Original title';

  @override
  String get catalogLibraryEmpty =>
      'Nothing tracked yet. Open a movie or series and tap Track.';

  @override
  String get catalogRemoveTooltip => 'Remove from library';

  @override
  String catalogWatchedEpisodesCount(int count) {
    return '$count episodes watched';
  }

  @override
  String catalogEpisodesCount(int count) {
    return '$count episodes';
  }

  @override
  String get catalogTrailerLabel => 'Trailer';

  @override
  String get catalogCastTitle => 'Cast';

  @override
  String get catalogTrailerLoading => 'Preparing trailer…';

  @override
  String get catalogTrailerUnavailable => 'Trailer could not be played here.';

  @override
  String get catalogOpenInBrowser => 'Open in browser';

  @override
  String get libraryCardTitle => 'My NZB library';

  @override
  String get libraryCardHint => 'Your NZBs with posters';

  @override
  String get libraryImport => 'Import NZBs';

  @override
  String get libraryAddFolder => 'Add folder';

  @override
  String get libraryRefresh => 'Refresh';

  @override
  String get libraryEmpty => 'Your NZB library is empty';

  @override
  String get libraryEmptyHint =>
      'Import .nzb files (with their .manifest.json if you have them) to see them here.';

  @override
  String get libraryPostersHint =>
      'Add a TMDB API key in Settings to show posters.';

  @override
  String get libraryRemove => 'Remove';

  @override
  String get libraryRemoveFolder => 'Stop scanning this folder';

  @override
  String libraryImported(String count) {
    return 'NZBs imported: $count';
  }

  @override
  String get libraryMovies => 'Movies';

  @override
  String get librarySeries => 'Series';

  @override
  String get libraryTabEmpty => 'Nothing here yet';

  @override
  String libraryEpisodes(String count) {
    return '$count episodes';
  }

  @override
  String librarySeason(String season) {
    return 'Season $season';
  }
}
