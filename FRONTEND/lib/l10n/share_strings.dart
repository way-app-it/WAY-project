import 'strings.dart';

/// Testi delle immagini da condividere. Escono dall'app e li legge chi WAY
/// non la conosce: niente gergo (task, ruggine, Core), solo parole comuni.
extension ShareStrings on S {
  String _t(String it, String en, String es, String fr) => switch (lang) {
        AppLang.it => it,
        AppLang.en => en,
        AppLang.es => es,
        AppLang.fr => fr,
      };

  // --- schermata ---
  String get shareAction => _t('Condividi', 'Share', 'Compartir', 'Partager');
  String get shareStyleNeon => 'Neon';
  String get shareStyleScene =>
      _t('Panorama', 'Landscape', 'Paisaje', 'Paysage');
  String get shareStylePhoto => _t('Foto', 'Photo', 'Foto', 'Photo');
  String get shareShowName => _t('Mostra il nome', 'Show the name',
      'Mostrar el nombre', 'Afficher le nom');
  String get shareShowGoal => _t('Mostra nome e valori',
      'Show name and values', 'Mostrar nombre y valores',
      'Afficher nom et valeurs');
  String get shareNameHidden => _t(
      'Ora non compare nell’immagine',
      'Right now it’s not in the image',
      'Ahora no aparece en la imagen',
      'Pour l’instant, absent de l’image');
  String get shareNameShown => _t(
      'Lo vedrà chi riceve l’immagine',
      'Anyone who gets the image will see it',
      'Lo verá quien reciba la imagen',
      'Visible par qui reçoit l’image');
  String get sharePhotoFailed => _t(
      'Non riesco ad aprire questa foto',
      'Can’t open this photo',
      'No se puede abrir esta foto',
      'Impossible d’ouvrir cette photo');

  // --- immagine ---
  String get shareDayTitle => _t('Giornata completata', 'Day complete',
      'Día completado', 'Journée réussie');
  String get shareStreakTitle => _t('Senza saltarne una',
      'Haven’t missed one', 'Sin fallar ni una', 'Sans en rater une');
  String get shareCleanTitle => _t('Un giorno alla volta',
      'One day at a time', 'Un día a la vez', 'Un jour à la fois');
  String get shareLevelTitle => _t('Ho alzato l’asticella',
      'I raised the bar', 'He subido el listón', 'J’ai placé la barre plus haut');
  String get shareGoalReached => _t('Obiettivo raggiunto', 'Goal reached',
      'Objetivo cumplido', 'Objectif atteint');
  String get shareGoalOnWay => _t('Verso l’obiettivo', 'On the way to my goal',
      'Camino al objetivo', 'En route vers l’objectif');
  String get shareWeekTitle => _t('La mia settimana', 'My week', 'Mi semana',
      'Ma semaine');

  String shareTimesInRow(int n) => n == 1
      ? _t('volta', 'time', 'vez', 'fois')
      : _t('volte di fila', 'times in a row', 'veces seguidas',
          'fois d’affilée');
  String shareWeeksInRow(int n) => n == 1
      ? _t('settimana', 'week', 'semana', 'semaine')
      : _t('settimane di fila', 'weeks in a row', 'semanas seguidas',
          'semaines d’affilée');
  String shareDaysInRow(int n) => n == 1
      ? _t('giorno', 'day', 'día', 'jour')
      : _t('giorni di fila', 'days in a row', 'días seguidos',
          'jours d’affilée');
  String get shareAverage =>
      _t('di media', 'on average', 'de media', 'en moyenne');
  String get shareHabits => _t('abitudini', 'habits', 'hábitos', 'habitudes');
  String get shareBonus => 'bonus';
  String get shareFullDays =>
      _t('giorni pieni', 'full days', 'días completos', 'jours pleins');
  String shareLevels(int n) => n == 1
      ? _t('livello', 'level', 'nivel', 'niveau')
      : _t('livelli', 'levels', 'niveles', 'niveaux');
  String shareSteps(int n) => n == 1
      ? _t('tappa', 'milestone', 'etapa', 'étape')
      : _t('tappe', 'milestones', 'etapas', 'étapes');
  String shareDays(int n) => n == 1
      ? _t('giorno', 'day', 'día', 'jour')
      : _t('giorni', 'days', 'días', 'jours');
  String shareFrom(String v) =>
      _t('da $v', 'from $v', 'desde $v', 'depuis $v');

  /// Testo che accompagna l'immagine (dove l'app di arrivo lo accetta).
  String shareCaption(String result) => _t('$result. Con WAY', '$result. With WAY',
      '$result. Con WAY', '$result. Avec WAY');
}
