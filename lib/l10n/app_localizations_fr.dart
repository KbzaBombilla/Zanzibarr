// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get appTitle => 'Zanzibarr';

  @override
  String get settingsTitle => 'Paramètres';

  @override
  String get appSectionTitle => 'Application';

  @override
  String get appSectionSubtitle =>
      'Les préférences de langue et d\'apparence sont enregistrées sur cet appareil.';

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
  String get languageLabel => 'Langue';

  @override
  String get themeLabel => 'Apparence';

  @override
  String get themeDark => 'Sombre';

  @override
  String get themeLight => 'Clair';

  @override
  String get advancedSettings => 'Paramètres avancés';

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
  String get play => 'Lecture';

  @override
  String get pause => 'Pause';

  @override
  String get selectNzbAndPlay => 'Sélectionner un NZB et lire';

  @override
  String get selectNzbHint =>
      'Ouvrir un fichier .nzb depuis le système de fichiers';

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
  String get engineStarting => 'Préparation du moteur de lecture local…';

  @override
  String get engineStartFailed =>
      'Impossible de démarrer le moteur de lecture local';

  @override
  String get engineStartFailedHint =>
      'Vérifiez les fichiers du moteur et l\'installation de l\'application, puis réessayez.';

  @override
  String get retry => 'Réessayer';

  @override
  String errorOpenNzb(String error) {
    return 'Impossible d\'ouvrir le fichier NZB : $error';
  }

  @override
  String get providerSettingsTooltip => 'Paramètres du fournisseur';

  @override
  String get backTooltip => 'Retour';

  @override
  String get providerTitle => 'Fournisseur';

  @override
  String get nntpSectionTitle => 'Connexion NNTP';

  @override
  String get nntpSectionSubtitle =>
      'Les informations sont stockées uniquement dans le trousseau sécurisé de cet appareil.';

  @override
  String get serverAddressLabel => 'Adresse du serveur';

  @override
  String get portLabel => 'Port';

  @override
  String get connectionLimitLabel => 'Limite de connexions';

  @override
  String get connectionLimitHint => 'Limite du forfait';

  @override
  String get usernameLabel => 'Nom d\'utilisateur';

  @override
  String get passwordLabel => 'Mot de passe';

  @override
  String get passwordShowTooltip => 'Afficher le mot de passe';

  @override
  String get passwordHideTooltip => 'Masquer le mot de passe';

  @override
  String get saveSecurelyLabel => 'Enregistrer en toute sécurité';

  @override
  String get savingLabel => 'Enregistrement…';

  @override
  String get settingsSaved =>
      'Paramètres enregistrés dans le stockage sécurisé.';

  @override
  String settingsSaveFailed(String error) {
    return 'Impossible d\'enregistrer : $error';
  }

  @override
  String get secureStorageUnavailable =>
      'Impossible d\'accéder au stockage sécurisé';

  @override
  String get connectionLimitWarning =>
      'Définir une limite de connexions supérieure à celle du forfait de votre fournisseur peut provoquer une erreur « trop de connexions ».';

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
    return '$field est obligatoire';
  }

  @override
  String validationIntegerRange(String field, int min, int max) {
    return '$field doit être compris entre $min et $max';
  }

  @override
  String get validationHostNoProtocol =>
      'Saisissez uniquement le nom du serveur, sans protocole ni port';

  @override
  String get validationHostInvalid => 'Saisissez un nom de serveur valide';

  @override
  String get closePlayer => 'Fermer le lecteur';

  @override
  String get fullscreen => 'Plein écran';

  @override
  String get subtitleControlsTooltip => 'Contrôles des sous-titres à l\'écran';

  @override
  String get miniPlayer => 'Mini-lecteur';

  @override
  String get exitMiniPlayer => 'Quitter le mini-lecteur';

  @override
  String get previousFrame => 'Image précédente';

  @override
  String get nextFrame => 'Image suivante';

  @override
  String get playbackSpeedTooltip => 'Vitesse de lecture';

  @override
  String get audioTrack => 'Piste audio';

  @override
  String get subtitleTrack => 'Piste de sous-titres';

  @override
  String get muteTooltip => 'Couper le son';

  @override
  String get unmuteTooltip => 'Rétablir le son';

  @override
  String get loadFromFile => 'Charger depuis un fichier…';

  @override
  String get auto => 'Auto';

  @override
  String get off => 'Désactivé';

  @override
  String get subtitleDecreaseTooltip => 'Réduire la taille des sous-titres';

  @override
  String get continueWatching => 'Reprendre la lecture';

  @override
  String get videoFitCover => 'Remplir l’écran';

  @override
  String get videoFitContain => 'Ajuster à l’écran';

  @override
  String get updateAvailable => 'Mise à jour disponible';

  @override
  String get updateNow => 'Mettre à jour';

  @override
  String get updateLater => 'Plus tard';

  @override
  String get updateSkip => 'Ignorer cette version';

  @override
  String get updateDownloading => 'Téléchargement de la mise à jour…';

  @override
  String get updateOpenPage => 'Ouvrir la page de téléchargement';

  @override
  String updateFailed(String error) {
    return 'Échec de la mise à jour : $error';
  }

  @override
  String get historyRemoveTooltip => 'Retirer de l\'historique';

  @override
  String historyRemaining(String time) {
    return '$time restantes';
  }

  @override
  String get subtitleColor => 'Couleur des sous-titres';

  @override
  String get subtitleIncreaseTooltip => 'Augmenter la taille des sous-titres';

  @override
  String get subtitleMoveUpTooltip => 'Déplacer les sous-titres vers le haut';

  @override
  String get subtitleMoveDownTooltip => 'Déplacer les sous-titres vers le bas';

  @override
  String get subtitleEarlierTooltip => 'Avancer les sous-titres de 0,1 seconde';

  @override
  String get subtitleLaterTooltip => 'Retarder les sous-titres de 0,1 seconde';

  @override
  String get closeSubtitleControlsTooltip =>
      'Fermer les contrôles des sous-titres';

  @override
  String get smartCanvasAreaLabel => 'Zone de recadrage Smart Canvas';

  @override
  String get smartCanvasSemanticsHint =>
      'Double-cliquez pour appliquer. Appuyez sur Échap pour annuler.';

  @override
  String get smartCanvasHintText => 'Double-clic : appliquer · Échap : annuler';

  @override
  String get cropHandleTopLeft => 'Poignée de recadrage en haut à gauche';

  @override
  String get cropHandleTopRight => 'Poignée de recadrage en haut à droite';

  @override
  String get cropHandleBottomLeft => 'Poignée de recadrage en bas à gauche';

  @override
  String get cropHandleBottomRight => 'Poignée de recadrage en bas à droite';

  @override
  String get statusPreparing => 'Préparation…';

  @override
  String get engineBadgePreparing => 'Préparation de libmpv natif…';

  @override
  String get errorProviderSettingsMissing =>
      'Les paramètres du fournisseur sont incomplets. Saisissez d\'abord vos informations dans l\'écran des paramètres.';

  @override
  String get statusConnecting =>
      'Connexion et récupération du premier segment (apprentissage de la structure)…';

  @override
  String statusReadingVideoStructure(String filename) {
    return 'Lecture de la structure de la vidéo : $filename';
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
    return 'Mise en mémoire tampon : $filename';
  }

  @override
  String statusPlaying(String filename) {
    return 'Lecture : $filename';
  }

  @override
  String statusWaitingTracks(String filename) {
    return 'En attente des pistes vidéo : $filename';
  }

  @override
  String bufferingPercent(String percent) {
    return ' $percent %';
  }

  @override
  String statusStartingVideo(String progress, String filename) {
    return 'Démarrage de la vidéo$progress : $filename';
  }

  @override
  String errorStreamStartTimeout(int seconds) {
    return 'Le flux Usenet n\'a pas pu démarrer dans un délai de $seconds secondes. La connexion au fournisseur, le premier segment ou le contenu du NZB ne répond peut-être pas.';
  }

  @override
  String errorVideoDetectTimeout(int seconds) {
    return 'La vidéo n\'a pas pu être reconnue dans un délai de $seconds secondes. Le NZB contient peut-être une archive en plusieurs parties/PAR2 au lieu d\'une vidéo directe, un segment est peut-être manquant ou le flux est illisible.';
  }

  @override
  String get engineBadgeDiskCacheOff => 'cache disque désactivé';

  @override
  String get engineBadgeSdrSafePath => 'chemin sécurisé SDR';

  @override
  String errorControlFailed(String error) {
    return 'Impossible d\'appliquer le contrôle : $error';
  }

  @override
  String errorZoomFailed(String error) {
    return 'Impossible d\'appliquer le zoom : $error';
  }

  @override
  String get errorPipUnavailable =>
      'Picture-in-Picture n\'est pas disponible sur cette plateforme.';

  @override
  String get fileTypeSubtitles => 'Sous-titres';

  @override
  String get fileTypeAudioFiles => 'Fichiers audio';

  @override
  String seekBackSeconds(int seconds) {
    return 'Reculer de $seconds secondes';
  }

  @override
  String seekForwardSeconds(int seconds) {
    return 'Avancer de $seconds secondes';
  }

  @override
  String get cancelCanvasEditing => 'Annuler la modification du canvas';

  @override
  String get resetCanvas => 'Réinitialiser le canvas';

  @override
  String get subtitleControls => 'Contrôles des sous-titres';

  @override
  String get loopSetA => 'Définir le point A';

  @override
  String get loopSetB => 'Définir le point B';

  @override
  String get loopClear => 'Effacer la boucle A–B';

  @override
  String get tuningMenuItem => 'Réglages vidéo et audio…';

  @override
  String get tuningDialogTitle => 'Vidéo et audio';

  @override
  String get closeTooltip => 'Fermer';

  @override
  String get videoPresetLabel => 'Préréglage vidéo';

  @override
  String get presetNatural => 'Naturel';

  @override
  String get presetCinema => 'Cinéma';

  @override
  String get presetVivid => 'Vif';

  @override
  String get gpuScalingLabel => 'Mise à l\'échelle GPU';

  @override
  String get presetLowPower => 'Économie d\'énergie';

  @override
  String get presetBalanced => 'Équilibré';

  @override
  String get presetQuality => 'Qualité';

  @override
  String get audioPresetLabel => 'Préréglage audio';

  @override
  String get presetDialogue => 'Dialogue';

  @override
  String get presetNight => 'Nuit';

  @override
  String get seekStepLabel => 'Pas de recherche';

  @override
  String get periodicInfoLabel => 'Infos périodiques';

  @override
  String get secondsUnitShort => 's';

  @override
  String get audioSyncLabel => 'Synchronisation audio';

  @override
  String get audioEarlierTooltip => 'Avancer l\'audio de 0,1 s';

  @override
  String get audioLaterTooltip => 'Retarder l\'audio de 0,1 s';

  @override
  String get decodingLabel => 'Décodage';

  @override
  String get decodingHardware => 'Matériel';

  @override
  String get decodingSoftware => 'Logiciel';

  @override
  String get compatibilityPlaybackLabel => 'Compatibility playback';

  @override
  String get compatibilityPlaybackHint =>
      'For black or incorrect video. Uses software decoding and SDR, and disables HDR/Dolby Vision output and video/DV filters. CPU use may increase; Dolby Vision colors may be inaccurate.';

  @override
  String get dynamicRangeLabel => 'Plage dynamique';

  @override
  String get hdrInfoText =>
      'Seuls les formats transportés par le contenu peuvent être sélectionnés ; les autres sont désactivés. Lorsque SDR est sélectionné, le contenu HDR est converti en bt.709 par mappage de tons (BT.2390 + détection des pics). HDR10+ est désactivé car libmpv ne peut pas détecter ses métadonnées dynamiques ; Dolby Vision est pris en charge sur les profils incluant une couche de base HDR10.';

  @override
  String get doneLabel => 'Terminé';

  @override
  String get videoPreparing => 'Préparation de la vidéo…';

  @override
  String get dvReshapeApplying =>
      'Application de la correction colorimétrique Dolby Vision…';

  @override
  String get dvReshapeActiveHw =>
      'Correction colorimétrique Dolby Vision active (décodage matériel)';

  @override
  String get dvReshapeActiveSw =>
      'Correction colorimétrique Dolby Vision active (décodage logiciel)';

  @override
  String get dvReshapeFailed =>
      'La correction colorimétrique Dolby Vision n\'a pas pu démarrer sur cet appareil. Touchez pour les détails.';

  @override
  String get dvReshapeFailedShort =>
      'La correction Dolby Vision n\'a pas pu démarrer — détails dans les réglages avancés.';

  @override
  String get dvReshapeDiagnosticsTitle => 'Diagnostic de la correction DV';

  @override
  String get dvReshapeDiagnosticsEmpty =>
      'Aucune ligne de journal du moteur capturée pour le filtre.';

  @override
  String get errFormatNotRecognized =>
      'Le format du média n\'a pas pu être reconnu. Le NZB contient peut-être une archive ou des données de récupération PAR2 au lieu d\'une vidéo directe.';

  @override
  String get errLocalStreamUnreadable =>
      'Impossible de lire le flux vidéo local. Un segment Usenet est peut-être manquant ou la connexion a été coupée.';

  @override
  String get errDecoderFailed =>
      'Le décodeur vidéo ou audio n\'a pas pu ouvrir le flux.';

  @override
  String get errPlayerGeneric => 'Le lecteur n\'a pas pu ouvrir le flux.';

  @override
  String get errNoMpvDetail => 'libmpv n\'a donné aucun détail.';

  @override
  String get errNoEngineDetail =>
      'Le moteur de streaming n\'a donné aucun détail.';

  @override
  String technicalDetail(String detail) {
    return 'Détail technique : $detail';
  }

  @override
  String get errProviderConnectionLimit =>
      'La limite de connexions simultanées du fournisseur Usenet a été atteinte. Fermez les autres sessions actives ou patientez puis réessayez. Si le problème persiste, réduisez le nombre de connexions dans l\'application à la limite de votre forfait.';

  @override
  String get errAuthFailed =>
      'Échec de l\'authentification Usenet. Vérifiez le nom d\'utilisateur et le mot de passe dans les réglages du fournisseur.';

  @override
  String get errRarEncrypted =>
      'L\'archive RAR est chiffrée. Les releases RAR protégées par mot de passe ne sont pas prises en charge ; choisissez une release empaquetée sans chiffrement (STORE).';

  @override
  String get err7zPassword =>
      'Le mot de passe de l\'archive 7z est manquant ou invalide. Choisissez le NZB qui porte le mot de passe dans ses métadonnées.';

  @override
  String get errArchiveCompressed =>
      'Cette archive est compressée. La lecture instantanée nécessite une release empaquetée sans compression (COPY/STORE, 7z/RAR).';

  @override
  String get errArchiveSolid =>
      'Cette archive est solide. La navigation aléatoire nécessite une release empaquetée en STORE non solide.';

  @override
  String get errRar4 =>
      'Cette archive RAR utilise l\'ancien format RAR4 (ou antérieur). Seules les releases RAR5 STORE sont lisibles.';

  @override
  String get errSplitArchiveBroken =>
      'L\'archive multi-parties (7z/RAR) est incomplète ou corrompue. Choisissez un NZB complet incluant tous les volumes et segments.';

  @override
  String get errMissingSegments =>
      'Le NZB est incomplet ou corrompu : tous les segments Usenet requis sont introuvables. Choisissez un autre NZB complet pour cette release.';

  @override
  String get errConnectionFailed =>
      'Impossible de se connecter au fournisseur Usenet. Vérifiez votre connexion internet, l\'adresse du serveur, le port et l\'accessibilité du fournisseur.';

  @override
  String get errNzbUnreadable =>
      'Le fichier NZB n\'a pas pu être lu ou est corrompu. Choisissez un fichier NZB valide et complet.';

  @override
  String get errArchiveNotPlayable =>
      'L\'archive (7z/RAR) dans le NZB n\'est pas lisible ou sa structure est corrompue. Choisissez une release STORE complète.';

  @override
  String get errNoPlayableMedia =>
      'Aucun flux vidéo pris en charge n\'a été trouvé dans le NZB. Choisissez une release avec des médias directs ou une archive STORE prise en charge.';

  @override
  String get errStreamStartupGeneric =>
      'Le flux n\'a pas pu démarrer. Vérifiez le contenu du NZB et la connexion du fournisseur.';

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
