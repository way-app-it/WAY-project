import 'package:flutter/widgets.dart';

import '../models/day_rating.dart' show DayRating;

/// Lingue supportate.
enum AppLang {
  it('Italiano', 'it'),
  en('English', 'en'),
  es('Español', 'es'),
  fr('Français', 'fr');

  const AppLang(this.nativeName, this.code);

  /// Nome nella propria lingua (endonimo), mai tradotto.
  final String nativeName;

  /// Codice locale (per MaterialApp).
  final String code;

  /// La prima lingua supportata tra quelle del telefono, in ordine di
  /// preferenza. Nessuna: inglese.
  static AppLang fromDevice(List<Locale> locales) {
    for (final locale in locales) {
      for (final l in values) {
        if (l.code == locale.languageCode) return l;
      }
    }
    return en;
  }
}

/// Stringhe localizzate. Sistema "a mano" (niente code-gen): ogni stringa e'
/// un getter che sceglie la lingua. Aggiungere una lingua = estendere `_p`.
/// Le lingue oltre it/en senza traduzione ricadono sull'inglese.
/// Si accede con `context.s.<stringa>` grazie a [L10nScope].
class S {
  const S(this.lang);

  final AppLang lang;

  String _p(String it, String en, [String? es, String? fr]) {
    switch (lang) {
      case AppLang.it:
        return it;
      case AppLang.en:
        return en;
      case AppLang.es:
        return es ?? en;
      case AppLang.fr:
        return fr ?? en;
    }
  }

  // --- promemoria (notifiche) ---
  String get notifChannel => _p('Promemoria WAY', 'WAY reminders',
      'Recordatorios de WAY', 'Rappels WAY');
  String get notifChannelDesc => _p('Disponibilità e scadenze delle task',
      'Task availability and deadlines', 'Disponibilidad y plazos de las tareas',
      'Disponibilité et échéances des tâches');
  String get notifDone => _p('Fatto', 'Done', 'Hecho', 'Fait');
  // Mantenimento: "Fatto" sarebbe ambiguo, si risponde se e' stata rispettata.
  String get notifKept => _p('Rispettata', 'Kept', 'Cumplida', 'Respectée');
  String get notifBroken => _p('Infranta', 'Broken', 'Incumplida', 'Rompue');
  String notifStart(String task) => _p('$task: è il momento',
      '$task: it’s time', '$task: es el momento', '$task : c’est le moment');
  String notifDeadline(String task, int minutes) => _p(
      '$task: scade tra $minutes minuti',
      '$task: $minutes minutes left',
      '$task: quedan $minutes minutos',
      '$task : plus que $minutes minutes');
  String notifStreak(int days) => _p(
      ' · non perdere la streak di $days giorni',
      ' · keep your $days-day streak',
      ' · no pierdas tu racha de $days días',
      ' · garde ta série de $days jours');
  String notifEvening(String task) => _p(
      '$task: rispettata oggi?',
      '$task: did you keep to it today?',
      '$task: ¿la has cumplido hoy?',
      '$task : respectée aujourd’hui ?');
  String notifCleanDay(String task) => _p(
      '$task: un altro giorno pulito',
      '$task: another clean day',
      '$task: otro día limpio',
      '$task : encore un jour sans craquer');
  String notifMany(int n) => _p(
      'Hai $n task da seguire oggi',
      'You have $n tasks to follow today',
      'Tienes $n tareas para hoy',
      'Tu as $n tâches à suivre aujourd’hui');
  String get notifBackupTitle => _p('WAY — backup', 'WAY — backup',
      'WAY — copia de seguridad', 'WAY — sauvegarde');
  String get notifBackupBody => _p(
      'Salva un backup esterno: Profilo, Condividi backup, Drive.',
      'Save an external backup: Profile, Share backup, Drive.',
      'Guarda una copia externa: Perfil, Compartir copia, Drive.',
      'Enregistre une sauvegarde externe : Profil, Partager, Drive.');

  // --- giorni e difficolta' ---
  /// Iniziali dei giorni, da lunedi'.
  List<String> get dayShort => switch (lang) {
        AppLang.it => const ['L', 'M', 'M', 'G', 'V', 'S', 'D'],
        AppLang.en => const ['M', 'T', 'W', 'T', 'F', 'S', 'S'],
        AppLang.es => const ['L', 'M', 'X', 'J', 'V', 'S', 'D'],
        AppLang.fr => const ['L', 'M', 'M', 'J', 'V', 'S', 'D'],
      };
  String get yesterdayCaps => _p('IERI', 'YESTERDAY', 'AYER', 'HIER');
  String daysAbbr(int n) => _p('${n}gg', '${n}d', '${n}d', '${n}j');
  String get difficultyEasy => _p('Facile', 'Easy', 'Fácil', 'Facile');
  String get difficultyMedium => _p('Media', 'Medium', 'Media', 'Moyenne');
  String get difficultyHard => _p('Difficile', 'Hard', 'Difícil', 'Difficile');

  // --- Wrapped ---
  String get wrappedReady => _p('nuovo Wrapped disponibile',
      'new Wrapped available', 'nuevo Wrapped disponible',
      'nouveau Wrapped disponible');
  String get wrappedArchive =>
      _p('I TUOI WRAPPED', 'YOUR WRAPPED', 'TUS WRAPPED', 'TES WRAPPED');
  String get wrappedNewTag => _p('NUOVO', 'NEW', 'NUEVO', 'NOUVEAU');
  String get wrappedWatch => _p('Guarda', 'Watch', 'Ver', 'Voir');
  String get wrappedPreview => _p('Anteprima Wrapped (mese in corso)',
      'Wrapped preview (this month)', 'Vista previa Wrapped (este mes)',
      'Aperçu Wrapped (ce mois-ci)');

  // --- testi prima fissi in italiano nelle schermate ---
  String get envHealthy => _p('Salute 100%: nessuna ruggine',
      'Health 100%: no rust', 'Salud 100%: sin óxido', 'Santé 100 % : pas de rouille');
  String get minLabel => _p('minimo', 'min', 'mínimo', 'min');
  String get requirementsCaps =>
      _p('REQUISITI', 'REQUIREMENTS', 'REQUISITOS', 'EXIGENCES');
  String get addRequirement => _p('+ aggiungi requisito', '+ add requirement',
      '+ añadir requisito', '+ ajouter une exigence');
  String get whenCaps => _p('QUANDO', 'WHEN', 'CUÁNDO', 'QUAND');
  String get moreOptions =>
      _p('Altre opzioni', 'More options', 'Más opciones', 'Plus d’options');
  String get typeCaps => _p('TIPO', 'TYPE', 'TIPO', 'TYPE');
  String get targetExample => _p('es. 3', 'e.g. 3', 'p. ej. 3', 'ex. 3');
  String get timingFixed => _p('Fissa', 'Fixed', 'Fija', 'Fixe');
  String get timingLinked => _p(
      'Collegata',
      'Linked',
      'Vinculada',
      'Liée');
  String get windowFree => _p('Libera', 'Open', 'Libre', 'Libre');
  String get editorLevelUp => 'LEVEL UP';
  String targetNow(String v) => _p('Ora $v: alzalo se ti viene facile',
      'Now $v: raise it if it feels easy', 'Ahora $v: súbelo si te resulta fácil',
      'Actuel $v : augmente-le si c’est facile');
  String targetFromTo(String a, String b) =>
      _p('Da $a a $b', 'From $a to $b', 'De $a a $b', 'De $a à $b');
  String get upgradeToNumber => _p(
      'Misura una quantità',
      'Track an amount',
      'Mide una cantidad',
      'Mesurer une quantité');
  String get keepAsCheck => _p('Lasciala a spunta', 'Keep it as a check',
      'Déjala como casilla', 'La garder en case à cocher');
  String get companionCaps => _p(
      'NUOVA TASK NELL’AMBIENTE',
      'NEW TASK IN THIS PLACE',
      'NUEVA TAREA EN EL ENTORNO',
      'NOUVELLE TÂCHE DANS CE LIEU');
  String get companionCapsCore =>
      _p('NUOVA TASK NEL CORE', 'NEW TASK IN THE CORE', 'NUEVA TAREA EN EL CORE',
          'NOUVELLE TÂCHE DANS LE CORE');
  String get companionAdd => _p(
      '+ aggiungi una task all’ambiente',
      '+ add a task to this place',
      '+ añadir una tarea al entorno',
      '+ ajouter une tâche à ce lieu');
  String get companionAddCore => _p('+ aggiungi una task al Core',
      '+ add a task to the Core', '+ añadir una tarea al Core',
      '+ ajouter une tâche au Core');
  String get companionNameHint => _p('es. Stretching dopo la corsa',
      'e.g. Stretching after the run', 'p. ej. Estiramientos tras correr',
      'ex. Étirements après la course');
  String companionNote(String main, bool core) => core
      ? _p(
          'Se $main scende di livello, questa esce dal Core. Per far salire $main tienila in salute.',
          'If $main levels down, this one leaves the Core. Keep it healthy to level up $main.',
          'Si $main baja de nivel, esta sale del Core. Mantenla sana para subir $main.',
          'Si $main perd un niveau, celle-ci quitte le Core. Garde-la en bonne santé pour faire monter $main.')
      : _p(
          'Se $main scende di livello, questa esce dall’ambiente. Per far salire $main tienila in salute.',
          'If $main levels down, this one leaves this place. Keep it healthy to level up $main.',
          'Si $main baja de nivel, esta sale del entorno. Mantenla sana para subir $main.',
          'Si $main perd un niveau, celle-ci quitte le lieu. Garde-la en bonne santé pour faire monter $main.');
  String upgradeWaitsFor(String name, int pct) => _p(
      'Level up in attesa: $name è al $pct% di salute (serve l’80%)',
      'Level up on hold: $name is at $pct% health (80% needed)',
      'Subida en espera: $name está al $pct% de salud (hace falta un 80%)',
      'Montée en attente : $name est à $pct % de santé (il faut 80 %)');
  String get editorReconfig =>
      _p('RICONFIGURA', 'RECONFIGURE', 'RECONFIGURAR', 'RECONFIGURER');
  String get editorEdit => _p('MODIFICA', 'EDIT', 'EDITAR', 'MODIFIER');
  String get hoursCaps => _p('ORARIO', 'TIME', 'HORARIO', 'HORAIRE');
  String get healthCaps => _p('SALUTE', 'HEALTH', 'SALUD', 'SANTÉ');
  String get targetCaps => 'TARGET';
  String get presentInCaps =>
      _p('PRESENTE IN', 'USED IN', 'PRESENTE EN', 'PRÉSENTE DANS');
  String criteriaCaps(int n) => _p('CRITERI ($n)',
      'CRITERIA ($n)', 'CRITERIOS ($n)',
      'CRITÈRES ($n)');
  String criteriaCount(int n) =>
      _p('$n criteri', '$n criteria', '$n criterios', '$n critères');
  String get newestFirst =>
      _p('↓ RECENTI', '↓ NEWEST', '↓ RECIENTES', '↓ RÉCENTS');
  String get oldestFirst => _p('↑ MENO RECENTI', '↑ OLDEST',
      '↑ MÁS ANTIGUOS', '↑ PLUS ANCIENS');
  String rustingNote(int health, int left) => _p(
      'Salute $health%. Falla ~$left volte di fila per togliere la ruggine, oppure rendila più facile.',
      'Health $health%. Do it ~$left times in a row to clear the rust, or make it easier.',
      'Salud $health%. Hazla ~$left veces seguidas para quitar el óxido, o hazla más fácil.',
      'Santé $health %. Fais-la ~$left fois de suite pour enlever la rouille, ou rends-la plus facile.');
  String outOfCoreToast(String name) => _p(
      '$name non è più nel Core',
      '$name is out of the Core',
      '$name ya no está en el Core',
      '$name n’est plus dans le Core');
  String inCoreToast(String name) => _p(
      '$name è nel Core',
      '$name is in the Core',
      '$name está en el Core',
      '$name est dans le Core');
  String get criterionExample => _p(
      'Es. almeno 45 minuti senza pause',
      'E.g. at least 45 minutes without a break',
      'P. ej. al menos 45 minutos sin pausa',
      'Ex. au moins 45 minutes sans pause');
  String healthPct(int h) =>
      _p('Salute $h%', 'Health $h%', 'Salud $h%', 'Santé $h%');
  String get healthFine => _p(
      'Nessuna ruggine: bonus pieno.',
      'No rust: full bonus.',
      'Sin óxido: bonus completo.',
      'Pas de rouille : bonus complet.');
  String healthRusty(String weight, int left) => _p(
      'Oggi vale ×$weight: farla rende di più, saltarla costa di più. Intanto frena il bonus. Per pulirla: ~$left ${left == 1 ? 'volta' : 'volte di fila'}.',
      'Worth ×$weight today: doing it pays more, skipping it costs more. Meanwhile it holds back your bonus. To clear it: ~$left ${left == 1 ? 'time' : 'times in a row'}.',
      'Hoy vale ×$weight: hacerla suma más, saltarla cuesta más. Mientras tanto frena el bonus. Para limpiarla: ~$left ${left == 1 ? 'vez' : 'veces seguidas'}.',
      'Elle vaut ×$weight aujourd’hui : la faire rapporte plus, la sauter coûte plus. En attendant, elle freine le bonus. Pour la nettoyer : ~$left ${left == 1 ? 'fois' : 'fois de suite'}.');
  /// Soglia della review, nella spia della salute (sotto soglia o no).
  String reviewAt(int health) => _p(
      'Se la salute scende al $health% puoi renderla più facile e azzerare la ruggine.',
      'If health drops to $health% you can make it easier and clear the rust.',
      'Si la salud baja al $health% puedes hacerla más fácil y borrar el óxido.',
      'Si la santé tombe à $health %, tu pourras la rendre plus facile et effacer la rouille.');
  String reviewOpen(int health) => _p(
      'Salute al $health% o meno: tocca Rivedi per renderla più facile e azzerare la ruggine.',
      'Health at $health% or less: tap Review to make it easier and clear the rust.',
      'Salud al $health% o menos: toca Revisar para hacerla más fácil y borrar el óxido.',
      'Santé à $health % ou moins : touche Revoir pour la rendre plus facile et effacer la rouille.');
  String get reviewCleansRust => _p(
      'Se confermi, la ruggine si azzera.',
      'Confirming clears the rust.',
      'Al confirmar, el óxido se borra.',
      'En confirmant, la rouille disparaît.');
  String get yourEnvironments => _p('I tuoi ambienti', 'Your places',
      'Tus entornos', 'Tes lieux');
  String get envExplain => _p(
      'Raccoglie le task di un luogo o di un periodo. Senza ambienti resta attivo solo il Core.',
      'It groups the tasks for a location or a period. Without one, only the Core is active.',
      'Reúne las tareas de un lugar o de un periodo. Sin entornos, solo queda activo el Core.',
      'Il regroupe les tâches d’un endroit ou d’une période. Sans lieu, seul le Core reste actif.');
  String get hubEmpty => _p('Hub vuoto', 'Empty hub', 'Hub vacío', 'Hub vide');
  String tasksLoaded(int n) => _p(
      '$n task attive',
      '$n active tasks',
      '$n tareas activas',
      '$n tâches actives');
  String get frequencyCaps =>
      _p('TIPOLOGIA', 'FREQUENCY', 'FRECUENCIA', 'FRÉQUENCE');
  String get periodDaily =>
      _p('Giornaliera', 'Daily', 'Diaria', 'Quotidienne');
  String get periodWeekly =>
      _p('Settimanale', 'Weekly', 'Semanal', 'Hebdomadaire');
  String get periodDailyNote => _p(
      'In tutti i giorni scelti.',
      'On every chosen day.',
      'Todos los días elegidos.',
      'Tous les jours choisis.');
  String get periodWeeklyNote => _p(
      'Una volta, in uno dei giorni scelti.',
      'Once, on any of the chosen days.',
      'Una vez, en uno de los días elegidos.',
      'Une fois, l’un des jours choisis.');
  String get fromHour => _p('Dalle', 'From', 'Desde', 'De');
  String get toHour => _p('Alle', 'To', 'Hasta', 'À');
  String get allDay =>
      _p('Tutto il giorno', 'All day', 'Todo el día', 'Toute la journée');
  String windowLengthNote(String len) => _p('Finestra di $len',
      '$len window', 'Ventana de $len', 'Fenêtre de $len');
  String get timeStepNote => _p('Passi di 5 minuti', '5-minute steps',
      'Pasos de 5 minutos', 'Pas de 5 minutes');
  String get timeAdjustedNote => _p(
      'Orario non possibile: usiamo il più vicino',
      'Time not available: using the closest one',
      'Hora no disponible: usamos la más cercana',
      'Heure impossible : on prend la plus proche');
  String get dayPctCaps => _p('% GIORNO', '% DAY', '% DÍA', '% JOUR');
  String get allDaysCaps => _p('TUTTI\nI GIORNI', 'EVERY\nDAY',
      'TODOS\nLOS DÍAS', 'TOUS\nLES JOURS');
  String get everyDay => _p('Tutti i giorni', 'Every day', 'Todos los días',
      'Tous les jours');
  String get selectAllCaps => _p('SELEZIONA\nTUTTI', 'SELECT\nALL',
      'SELECCIONAR\nTODOS', 'TOUT\nSÉLECTIONNER');
  String rewardGoal(String name) => _p('Obiettivo: $name', 'Goal: $name',
      'Objetivo: $name', 'Objectif : $name');
  String get rewardGoalSub => _p('Traguardo del giorno', 'Today’s milestone',
      'Meta del día', 'Étape du jour');
  String rewardTaskDone(int level) => _p('Completata · LV$level',
      'Done · LV$level', 'Hecha · LV$level', 'Faite · LV$level');
  String get rewardDayDone => _p('Giornata completata', 'Day complete',
      'Día completado', 'Journée réussie');
  String get rewardAllClosed => _p(
      'tutte le task fatte',
      'all tasks done',
      'todas las tareas hechas',
      'toutes les tâches faites');
  String get rewardTodayTarget => _p('Target di oggi', 'Today’s target',
      'Objetivo de hoy', 'Objectif du jour');
  String rewardDoneOf(int done, int total) => _p('$done su $total task',
      '$done of $total tasks', '$done de $total tareas',
      '$done sur $total tâches');
  String rewardStreak(int n) => _p('$n giorni di fila', '$n days in a row',
      '$n días seguidos', '$n jours d’affilée');
  String rewardLevelUp(String name, int level) => _p('$name sale a LV$level',
      '$name reaches LV$level', '$name sube a LV$level',
      '$name passe au LV$level');
  String get rewardLevelUnlocked => _p('Nuovo livello sbloccato',
      'New level unlocked', 'Nuevo nivel desbloqueado',
      'Nouveau niveau débloqué');
  String get rewardLevelPassage => _p('Passaggio di livello', 'Level up',
      'Subida de nivel', 'Passage de niveau');
  String get rewardAsksMore => _p('Ora la task chiede di più',
      'Now the task asks for more', 'Ahora la tarea pide más',
      'La tâche en demande plus maintenant');

  String levelUpNowFor(String name) => _p('Sali ora: $name',
      'Level up now: $name', 'Sube ya: $name', 'Monte maintenant : $name');
  String get levelUpSuggestedHint => _p(
      'Ormai ti viene facile',
      'It’s become easy for you',
      'Ya te resulta fácil',
      'C’est devenu facile pour toi');

  String get refreshToday => _p('Aggiorna Oggi', 'Refresh Today',
      'Actualizar Hoy', 'Actualiser Aujourd’hui');
  String get todayRefreshed =>
      _p('Aggiornato', 'Updated', 'Actualizado', 'Actualisé');

  String upgradeIn(int level, int left) => _p(
      'ancora $left per LV$level',
      '$left more to LV$level',
      '$left más para LV$level',
      'encore $left pour LV$level');

  String coreCardSub(int n) => _p(
      '$n task · in tutti gli ambienti con il Core attivo',
      '$n tasks · in every place with the Core on',
      '$n tareas · en todos los entornos con el Core activo',
      '$n tâches · dans tous les lieux où le Core est actif');

  String get tasksInCore => _p(
      'Task nel Core',
      'Tasks in the Core',
      'Tareas del Core',
      'Tâches du Core');

  String get info => _p('Info', 'Info', 'Info', 'Info');
  String get bonusRustInfo => _p(
      'Il bonus cresce con le serie, da 3 giorni di fila, e quando superi il target. Arriva fino a +60%, massimo +30% per task.\n\nLa ruggine toglie una percentuale del bonus. Cresce quando salti una task, molto meno dopo una serie lunga.\n\nOgni volta che completi la task ne togli un po’, di più se la fai di fila o superi il target.',
      'Your bonus grows with streaks, from 3 days in a row, and when you beat a target. It goes up to +60%, with +30% at most per task.\n\nRust takes away a percentage of the bonus. It grows when you skip a task, much less after a long streak.\n\nEach time you do the task you clear some of it, more if you do it in a row or beat the target.',
      'El bonus crece con las rachas, desde 3 días seguidos, y cuando superas el objetivo. Llega hasta +60%, con un máximo de +30% por tarea.\n\nEl óxido quita un porcentaje del bonus. Crece cuando te saltas una tarea, mucho menos tras una racha larga.\n\nCada vez que haces la tarea quitas un poco, más si la haces seguida o superas el objetivo.',
      'Le bonus augmente avec les séries, dès 3 jours d’affilée, et quand tu dépasses l’objectif. Il monte jusqu’à +60 %, avec +30 % maximum par tâche.\n\nLa rouille enlève un pourcentage du bonus. Elle augmente quand tu sautes une tâche, bien moins après une longue série.\n\nChaque fois que tu fais la tâche, tu en enlèves un peu, plus si tu la fais de suite ou si tu dépasses l’objectif.');
  String bonusState(int active, int paused) => _p(
      'Bonus +$active%${paused > 0 ? ', la ruggine ne toglie il $paused%' : ''}',
      'Bonus +$active%${paused > 0 ? ', rust takes $paused% of it' : ''}',
      'Bonus +$active%${paused > 0 ? ', el óxido quita el $paused%' : ''}',
      'Bonus +$active %${paused > 0 ? ', la rouille en enlève $paused %' : ''}');

  String get chartLegendTitle => _p('Colori del grafico', 'Chart colors',
      'Colores del gráfico', 'Couleurs du graphique');
  String get chartLegendBody => _p(
      'Il colore indica il bonus di quei giorni, tolta la ruggine.',
      'The color shows the bonus on those days, after rust.',
      'El color indica el bonus de esos días, descontado el óxido.',
      'La couleur indique le bonus de ces jours-là, rouille déduite.');
  String get legendHabits =>
      _p('Bonus fino a +5%', 'Bonus up to +5%', 'Bonus hasta +5%',
      'Bonus jusqu’à +5 %');
  String get legendHalf =>
      _p('Bonus +25%', 'Bonus +25%', 'Bonus +25%', 'Bonus +25 %');
  String get legendBonus =>
      _p('Bonus +50% o più', 'Bonus +50% or more', 'Bonus +50% o más',
      'Bonus +50 % ou plus');
  String get ringLegendBase =>
      _p('Abitudini fatte', 'Habits done', 'Hábitos hechos', 'Habitudes faites');

  // --- generali ---
  String get ok => 'OK';
  String get cancel => _p('Annulla', 'Cancel', 'Cancelar', 'Annuler');
  String get save => _p('Salva', 'Save', 'Guardar', 'Enregistrer');

  // --- account ---
  String get account => 'Account';
  String get decrease => _p('Diminuisci', 'Decrease', 'Disminuir', 'Diminuer');
  String get increase => _p('Aumenta', 'Increase', 'Aumentar', 'Augmenter');
  String get markDone => _p('Segna come fatta', 'Mark as done',
      'Marcar como hecha', 'Marquer comme faite');
  String get editName => _p('Modifica nome', 'Edit name', 'Editar nombre',
      'Modifier le nom');
  String get localOnlyTitle => _p('I tuoi dati restano qui',
      'Your data stays here', 'Tus datos se quedan aquí',
      'Tes données restent ici');
  String get localOnlyBody => _p(
      'Niente account né server: è tutto solo su questo telefono. Fai un backup qui sotto.',
      'No account, no servers: everything stays on this phone. Make a backup below.',
      'Sin cuenta ni servidores: todo está solo en este teléfono. Haz una copia aquí abajo.',
      'Ni compte ni serveur : tout reste sur ce téléphone. Fais une sauvegarde ci-dessous.');
  String get localProfile =>
      _p('Profilo locale', 'Local profile', 'Perfil local', 'Profil local');
  String get yourName => _p('Il tuo nome', 'Your name', 'Tu nombre', 'Ton nom');
  String get whatsYourName => _p(
      'Come ti chiami', "What's your name", '¿Cómo te llamas?', 'Comment t’appelles-tu');
  String get soon => _p('presto', 'soon', 'pronto', 'bientôt');

  // --- sezioni ---
  String get language => _p('Lingua', 'Language', 'Idioma', 'Langue');
  String get backupAndData => _p(
      'Backup e dati', 'Backup & data', 'Copia y datos', 'Sauvegarde et données');
  String get developer =>
      _p('Sviluppatore', 'Developer', 'Desarrollador', 'Développeur');

  // --- backup ---
  String get shareBackup => _p(
      'Condividi backup (Drive / File)',
      'Share backup (Drive / Files)',
      'Compartir copia (Drive / Archivos)',
      'Partager la sauvegarde (Drive / Fichiers)');
  String get importBackup => _p(
      'Importa backup dagli appunti',
      'Import backup from clipboard',
      'Importar copia del portapapeles',
      'Importer la sauvegarde du presse-papiers');
  String get exportBackupClipboard => _p(
      'Copia backup negli appunti',
      'Copy backup to clipboard',
      'Copiar los datos al portapapeles',
      'Copier la sauvegarde dans le presse-papiers');
  String get shareFailed => _p('Condivisione non riuscita', 'Share failed',
      'No se pudo compartir', 'Échec du partage');
  String get backupRestored => _p('Backup ripristinato', 'Backup restored',
      'Copia restaurada', 'Sauvegarde restaurée');
  String get backupInvalid => _p(
      'Backup non valido', 'Invalid backup', 'Copia no válida', 'Sauvegarde non valide');
  String get backupCopied => _p(
      'Backup copiato',
      'Backup copied',
      'Copia lista en el portapapeles',
      'Sauvegarde copiée');
  String get saveBackupFile => _p(
      'Salva backup su file',
      'Save backup to file',
      'Guardar copia en archivo',
      'Enregistrer la sauvegarde dans un fichier');
  String get importBackupFile => _p(
      'Importa backup da file',
      'Import backup from file',
      'Importar copia desde archivo',
      'Importer la sauvegarde depuis un fichier');
  String get backupSaved => _p('Backup salvato', 'Backup saved',
      'Copia guardada', 'Sauvegarde enregistrée');
  String get backupSaveFailed => _p(
      'Salvataggio non riuscito',
      'Could not save the file',
      'No se pudo guardar el archivo',
      'Impossible d’enregistrer le fichier');
  String get backupFileUnreadable => _p(
      'Impossibile leggere il file',
      'Could not read the file',
      'No se pudo leer el archivo',
      'Impossible de lire le fichier');
  String get backupReplaceTitle => _p(
      'Ripristinare il backup?',
      'Restore this backup?',
      '¿Restaurar esta copia?',
      'Restaurer cette sauvegarde ?');
  String get backupReplaceBody => _p(
      'Il backup sostituirà i dati su questo telefono.',
      'The backup will replace the data on this phone.',
      'La copia sustituirá los datos de este teléfono.',
      'La sauvegarde remplacera les données de ce téléphone.');
  String get backupOverwriteTitle => _p(
      'Stai per sostituire i tuoi dati',
      'You are about to replace your data',
      'Vas a sustituir tus datos',
      'Tu vas remplacer tes données');
  String get backupIsEmpty => _p(
      'Questo backup è vuoto: perderesti tutti i dati.',
      'This backup is empty: you would lose all your data.',
      'Esta copia está vacía: perderías todos tus datos.',
      'Cette sauvegarde est vide : tu perdrais toutes tes données.');
  String get backupIsOlder => _p(
      'Il backup è più vecchio dei dati sul telefono.',
      'The backup is older than the data on this phone.',
      'La copia es más antigua que los datos del teléfono.',
      'La sauvegarde est plus ancienne que les données du téléphone.');
  String get backupIsConflict => _p(
      'Il backup è diverso dai dati sul telefono.',
      'The backup differs from the data on this phone.',
      'La copia es distinta de los datos del teléfono.',
      'La sauvegarde est différente des données du téléphone.');
  String get backupOnPhone => _p('Su questo telefono', 'On this phone',
      'En este teléfono', 'Sur ce téléphone');
  String get backupInFile =>
      _p('Nel backup', 'In the backup', 'En la copia', 'Dans la sauvegarde');
  String get backupRowDays => _p('Giorni registrati', 'Days logged',
      'Días registrados', 'Jours enregistrés');
  String get backupReplaceAction => _p('Sostituisci i dati', 'Replace data',
      'Sustituir los datos', 'Remplacer les données');
  String get backupInvalidBody => _p(
      'Non è un backup di WAY o è incompleto. I tuoi dati non sono cambiati.',
      'It’s not a WAY backup, or it’s incomplete. Your data hasn’t changed.',
      'No es una copia de WAY o está incompleta. Tus datos no han cambiado.',
      'Ce n’est pas une sauvegarde WAY, ou elle est incomplète. Tes données n’ont pas changé.');
  String get backupTooNewTitle => _p('Aggiorna WAY', 'Update WAY',
      'Actualiza WAY', 'Mets WAY à jour');
  String get backupTooNewBody => _p(
      'Il backup viene da una versione più recente. Aggiorna l’app e riprova. I tuoi dati non sono cambiati.',
      'This backup comes from a newer version. Update the app and try again. Your data hasn’t changed.',
      'La copia es de una versión más reciente. Actualiza la app e inténtalo de nuevo. Tus datos no han cambiado.',
      'Cette sauvegarde vient d’une version plus récente. Mets l’app à jour et réessaie. Tes données n’ont pas changé.');
  String get backupRestoreFailed => _p(
      'Ripristino non riuscito. I tuoi dati non sono cambiati.',
      'Restore failed. Your data hasn’t changed.',
      'No se pudo restaurar. Tus datos no han cambiado.',
      'Échec de la restauration. Tes données n’ont pas changé.');
  String get backupUndoRestore => _p(
      'Annulla l’ultimo ripristino',
      'Undo the last restore',
      'Deshacer la última restauración',
      'Annuler la dernière restauration');
  String backupUndoSub(String when) => _p(
      'Torna ai dati del $when',
      'Go back to your data from $when',
      'Vuelve a los datos del $when',
      'Revenir aux données du $when');
  String get restore =>
      _p('Ripristina', 'Restore', 'Restaurar', 'Restaurer');

  // --- debug / strumenti ---
  String get devUnlocked => _p('Strumenti sviluppatore sbloccati',
      'Developer tools unlocked', 'Herramientas de desarrollador desbloqueadas',
      'Outils développeur débloqués');
  String get devHidden =>
      _p('Strumenti nascosti', 'Tools hidden', 'Herramientas ocultas', 'Outils masqués');
  String devMissing(int n) =>
      _p('Mancano $n…', '$n to go…', 'Faltan $n…', 'Encore $n…');
  String get prototypeMode => _p('MODALITÀ PROTOTIPO', 'PROTOTYPE MODE',
      'MODO PROTOTIPO', 'MODE PROTOTYPE');
  String get modeProxy => 'Proxy';
  String get modeFromZero => _p('Configura da 0', 'Set up from zero',
      'Configurar desde cero', 'Configurer de zéro');
  String get sendTestNotif => _p('Invia notifica di test',
      'Send test notification', 'Enviar notificación de prueba',
      'Envoyer une notification test');
  String get testNotifSent => _p('Notifica di test inviata',
      'Test notification sent', 'Notificación de prueba enviada',
      'Notification test envoyée');
  String get rescheduleReminders => _p('Riprogramma promemoria',
      'Reschedule reminders', 'Reprogramar recordatorios',
      'Replanifier les rappels');
  String remindersScheduled(int n) => _p('Promemoria programmati: $n',
      'Reminders scheduled: $n', 'Recordatorios programados: $n',
      'Rappels programmés : $n');
  String get notifIn1Min => _p('Notifica tra 1 minuto (test)',
      'Notification in 1 minute (test)', 'Notificación en 1 minuto (prueba)',
      'Notification dans 1 minute (test)');
  String get scheduledNotifTest => _p('Test notifica programmata',
      'Scheduled notification test', 'Prueba de notificación programada',
      'Test de notification programmée');
  String get bonusReport =>
      _p('Report bonus', 'Bonus report', 'Informe de bonus', 'Rapport bonus');
  String get bonusComposition => _p('Composizione bonus', 'Bonus breakdown',
      'Desglose del bonus', 'Détail du bonus');
  String get resetThisMode => _p('Reimposta questa modalità', 'Reset this mode',
      'Restablecer este modo', 'Réinitialiser ce mode');
  String get archiveReset => _p('Archivio reimpostato', 'Archive reset',
      'Archivo restablecido', 'Archive réinitialisée');
  String get hideDevTools => _p('Nascondi strumenti sviluppatore',
      'Hide developer tools', 'Ocultar herramientas de desarrollador',
      'Masquer les outils développeur');

  // --- home ---
  String get todayExecution => _p(
      'Esecuzione di oggi', "Today's tasks", 'Tareas de hoy', 'Tâches du jour');
  String get filterAvailable =>
      _p('Disponibili', 'Available', 'Disponibles', 'Disponibles');
  String get filterAll => _p('Tutte', 'All', 'Todas', 'Toutes');
  String get freeDay =>
      _p('Giornata libera', 'Free day', 'Día libre', 'Journée libre');
  String doneOfTotal(int done, int total) => _p('$done su $total completate',
      '$done of $total done', '$done de $total hechas', '$done sur $total faites');
  // Level up anticipato e celebrazione dello sblocco.
  String earlyShort(int days, int need) => _p('Anticipato $days/$need',
      'Early $days/$need', 'Anticipada $days/$need', 'Anticipé $days/$need');
  String get reasonEither => _p(
      'Ogni giorno oltre il 150% del target, o nel primo 30% dell’orario',
      'Every day over 150% of the target, or in the first 30% of the time window',
      'Cada día por encima del 150% del objetivo, o en el primer 30% del horario',
      'Chaque jour au-delà de 150 % de l’objectif, ou dans les premiers 30 % du créneau');
  String get earlyInfoFoot => _p(
      'Un pallino per ogni giorno riuscito. Quando sono pieni sali prima; se ne salti uno si svuotano.',
      'One dot for each day you make it. Fill them all to level up early; miss a day and they empty.',
      'Un punto por cada día logrado. Al llenarlos subes antes; si fallas un día, se vacían.',
      'Un point par jour réussi. Une fois pleins, tu montes plus tôt ; un jour manqué les vide.');
  String get earlyUnlockedLine => _p('Level up anticipato sbloccato',
      'Early level up unlocked', 'Subida anticipada desbloqueada',
      'Montée anticipée débloquée');
  String get levelUpEarly => _p('Sali prima', 'Level up early', 'Sube antes',
      'Monte plus tôt');
  String get unlockEyebrow => _p('Level up sbloccato', 'Level up unlocked',
      'Subida desbloqueada', 'Montée débloquée');
  String get unlockEyebrowEarly => _p('Level up anticipato',
      'Early level up', 'Subida anticipada', 'Montée anticipée');
  String unlockTitle(String name) => _p('$name è pronta a salire',
      '$name is ready to level up', '$name está lista para subir',
      '$name est prête à monter');
  String reasonHealthDays(int n) => _p('$n giorni di fila al 100% di salute',
      '$n days in a row at 100% health', '$n días seguidos al 100% de salud',
      '$n jours d’affilée à 100 % de santé');
  String get reasonOverTarget => _p(
      'Ogni giorno oltre il 150% del target',
      'Every day over 150% of the target',
      'Cada día por encima del 150% del objetivo',
      'Chaque jour au-delà de 150 % de l’objectif');
  String get reasonWindow => _p(
      'Ogni giorno nel primo 30% dell’orario',
      'Every day in the first 30% of the time window',
      'Cada día en el primer 30% del horario',
      'Chaque jour dans les premiers 30 % du créneau');
  String get reasonOverOrWindow => _p(
      'Ogni giorno +50% sul target o nel primo 30% dell’orario',
      'Every day 50% over target, or in the first 30% of the time window',
      'Cada día un 50% más del objetivo, o en el primer 30% del horario',
      'Chaque jour 50 % de plus que l’objectif, ou dans les premiers 30 % du créneau');
  String reasonStandard(int n) => _p(
      'Completata $n volte',
      'Done $n times',
      'Completada $n veces',
      'Réussie $n fois');
  String earlyOrWait(int n) => _p(
      'Puoi salire ora, o aspettare ancora $n ${n == 1 ? 'completamento' : 'completamenti'}.',
      'Level up now, or wait for $n more ${n == 1 ? 'completion' : 'completions'}.',
      'Sube ahora o espera $n ${n == 1 ? 'vez' : 'veces'} más.',
      'Monte maintenant, ou attends encore $n ${n == 1 ? 'réussite' : 'réussites'}.');
  String get ctaLevelUp => _p('Sali di livello', 'Level up', 'Subir de nivel',
      'Monter de niveau');
  String get ctaLater => _p('Più tardi', 'Later', 'Más tarde', 'Plus tard');
  String suggestedTargetNote(String v) => _p(
      'Ultimamente hai sempre fatto almeno $v: ripartiamo da qui.',
      'You’ve been doing at least $v lately: let’s start there.',
      'Últimamente siempre has hecho al menos $v: partimos de ahí.',
      'Ces derniers temps tu as toujours fait au moins $v : on part de là.');

  String get bonusLabel => _p('BONUS COSTANZA', 'CONSISTENCY BONUS',
      'BONUS DE CONSTANCIA', 'BONUS DE RÉGULARITÉ');
  String get levelUpNow => _p('Sali ora', 'Level up now', 'Sube ya', 'Monte maintenant');
  String get hintRaiseTarget => _p(
      'Superi spesso il target: alzalo.',
      'You often beat the target: raise it.',
      'Superas a menudo el objetivo: súbelo.',
      'Tu dépasses souvent l’objectif : augmente-le.');
  String get hintNarrowWindow => _p(
      'La fai sempre presto: accorcia l’orario.',
      'You always do it early: shorten the time window.',
      'Siempre la haces pronto: acorta el horario.',
      'Tu la fais toujours tôt : raccourcis le créneau.');
  String get hintHarderCriteria => _p(
      'Sei costante: aggiungi o alza un requisito.',
      'You’re consistent: add or raise a requirement.',
      'Eres constante: añade o endurece un requisito.',
      'Tu es régulier : ajoute ou durcis une exigence.');
  String get flashEarlyUpgrade => _p('Sembra facile: puoi salire di livello',
      'Looks easy: you can level up', 'Parece fácil: puedes subir de nivel',
      'Ça a l\'air facile : tu peux monter de niveau');
  String get yesterdayReview => _p('Ieri — rivedi', 'Yesterday — review',
      'Ayer — revisar', 'Hier — revoir');
  String get reviewSubtitle => _p(
      'Puoi correggerla fino a stasera',
      'You can fix it until tonight',
      'Puedes corregirlo hasta esta noche',
      'Tu peux corriger jusqu’à ce soir');
  String get relapseToday =>
      _p('Ricaduta oggi', 'Relapsed today', 'Recaída hoy', 'Rechute aujourd’hui');
  String cleanStreak(int days, String reward) => _p(
      'Pulito · ${days}g · +$reward',
      'Clean · ${days}d · +$reward',
      'Limpio · ${days}d · +$reward',
      'Sans craquer · ${days}j · +$reward');
  String get relapse => _p('Ricaduta', 'Relapse', 'Recaída', 'Rechute');
  String get archive => _p('Archivia', 'Archive', 'Archivar', 'Archiver');
  String get reconfigure => _p('Rivedi', 'Review', 'Revisar', 'Revoir');
  String get levelUp => 'Level up';
  String get hide => _p('Nascondi', 'Hide', 'Ocultar', 'Masquer');
  String get maintenance =>
      _p('Mantenimento', 'Maintenance', 'Mantenimiento', 'Maintien');
  String get pts => _p('pt', 'pts', 'pt', 'pt');
  String greeting(int hour) => hour < 12
      ? _p('Buongiorno', 'Good morning', 'Buenos días', 'Bonjour')
      : (hour < 18
          ? _p('Buon pomeriggio', 'Good afternoon', 'Buenas tardes', 'Bon après-midi')
          : _p('Buonasera', 'Good evening', 'Buenas noches', 'Bonsoir'));
  String get emptyEnvBody => _p(
      'Oggi qui non c’è niente in programma.',
      'Nothing planned here today.',
      'Hoy no hay nada previsto aquí.',
      'Rien de prévu ici aujourd’hui.');

  String get emptyAllDoneTitle => _p('Tutto fatto per oggi',
      'All done for today', 'Todo hecho por hoy', 'Tout est fait pour aujourd’hui');
  String get emptyAllDoneBody => _p(
      'Le trovi in «Tutte».',
      'Find them under “All”.',
      'Las encuentras en «Todas».',
      'Retrouve-les dans « Toutes ».');
  String get emptyLaterTitle => _p(
      'Per ora niente da fare',
      'Nothing to do right now',
      'Nada que hacer por ahora',
      'Rien à faire pour le moment');
  String emptyLaterBody(String time) => _p(
      'La prossima si apre alle $time. In «Tutte» vedi la giornata.',
      'The next one opens at $time. See the whole day under “All”.',
      'La próxima se abre a las $time. En «Todas» ves todo el día.',
      'La prochaine s’ouvre à $time. Toute la journée est dans « Toutes ».');
  String get emptyHiddenTitle => _p('Hai nascosto le task rimaste',
      'You hid the remaining tasks', 'Has ocultado las tareas restantes',
      'Tu as masqué les tâches restantes');
  String get emptyHiddenBody => _p(
      'Tocca l’occhio in alto per rivederle.',
      'Tap the eye at the top to show them.',
      'Toca el ojo de arriba para verlas.',
      'Touche l’œil en haut pour les revoir.');
  String get emptyClosedTitle => _p(
      'Tempo scaduto per oggi',
      'Time’s up for today',
      'Se acabó el tiempo por hoy',
      'C’est fini pour aujourd’hui');
  String get emptyClosedBody => _p(
      'Le task rimaste non si possono più fare. Le vedi in «Tutte».',
      'The remaining tasks have expired. See them under “All”.',
      'Las tareas restantes ya no se pueden hacer. Las ves en «Todas».',
      'Les tâches restantes ne sont plus faisables. Elles sont dans « Toutes ».');

  // --- trend ---
  String get healthy =>
      _p('SENZA RUGGINE', 'NO RUST', 'SIN ÓXIDO', 'SANS ROUILLE');
  String get backToToday => _p('Oggi', 'Today', 'Hoy', 'Aujourd’hui');
  String perPoint(int n) => _p('1 punto = $n g', '1 point = $n d',
      '1 punto = $n d', '1 point = $n j');
  String daysCut(int n) => _p('${n}g', '${n}d', '${n}d', '${n}j');
  // Cambio d'ambiente segnato sui grafici.
  String get envChangeCaps => _p('CAMBIO AMBIENTE', 'PLACE CHANGE',
      'CAMBIO DE ENTORNO', 'CHANGEMENT DE LIEU');
  String get envRemoved => _p(
      'ambiente eliminato',
      'deleted place',
      'entorno eliminado',
      'lieu supprimé');
  String get rangeWeek => _p('7 giorni', '7 days', '7 días', '7 jours');
  String get rangeMonth => _p('30 giorni', '30 days', '30 días', '30 jours');
  String get rangeYear => _p('Storico', 'All', 'Histórico', 'Historique');
  // Periodo e grafico.
  String get periodTwoWeeks =>
      _p('2 settimane', '2 weeks', '2 semanas', '2 semaines');
  String get periodThreeMonths => _p('3 mesi', '3 months', '3 meses', '3 mois');
  String get periodAll => _p('Tutto', 'All', 'Todo', 'Tout');
  String get periodLabel => _p('Periodo', 'Period', 'Periodo', 'Période');
  String get vsTwoWeeks => _p('sulle 2 settimane prima', 'on the 2 weeks before',
      'que las 2 semanas anteriores', 'que les 2 semaines d’avant');
  String get vsThreeMonths => _p('sui 3 mesi prima', 'on the 3 months before',
      'que los 3 meses anteriores', 'que les 3 mois d’avant');
  String get vsFirstMonth => _p('sul primo mese', 'on the first month',
      'que el primer mes', 'que le premier mois');
  String get trendNoCompare => _p(
      'Dati ancora insufficienti per un confronto',
      'Not enough data to compare yet',
      'Aún faltan datos para comparar',
      'Pas encore assez de données pour comparer');
  String get trendSame =>
      _p('Uguale', 'Same', 'Igual', 'Pareil');
  String moreThan(String v) =>
      _p('$v in più', '$v more', '$v más', '$v de plus');
  String lessThan(String v) =>
      _p('$v in meno', '$v less', '$v menos', '$v de moins');
  String get pointsPerDay => _p('punti al giorno', 'points a day',
      'puntos al día', 'points par jour');
  String lastDays(int n) => _p('Ultimi $n giorni', 'Last $n days',
      'Últimos $n días', '$n derniers jours');
  String get onAverage => _p('in media', 'on average', 'de media', 'en moyenne');
  String chartBefore(String v) =>
      _p('prima $v', 'before $v', 'antes $v', 'avant $v');
  String chartTarget(String v) =>
      _p('target $v', 'target $v', 'objetivo $v', 'objectif $v');
  String get trendEmptyTitle => _p(
      'Ancora nessun dato',
      'No data yet',
      'Aún no hay datos',
      'Pas encore de données');
  String get trendEmptyBody => _p(
      'Completa la prima task per vedere come vai.',
      'Complete your first task to see how you’re doing.',
      'Completa la primera tarea para ver cómo vas.',
      'Fais ta première tâche pour voir où tu en es.');
  String get trendInfo => _p(
      'Il numero grande è il giorno a destra nel grafico. Per oggi la percentuale stima come chiuderai: conta i punti fatti e quelli che di solito fai più tardi.',
      'The big number is the day on the right of the chart. For today, the percentage estimates how you’ll finish: points so far plus what you usually do later.',
      'El número grande es el día a la derecha del gráfico. Para hoy, el porcentaje estima cómo acabarás: los puntos hechos y los que sueles hacer más tarde.',
      'Le grand nombre est le jour à droite du graphique. Pour aujourd’hui, le pourcentage estime ta fin de journée : les points faits et ceux que tu fais d’habitude plus tard.');
  // Il giorno contro la sua media.
  String get pointsToday =>
      _p('punti oggi', 'points today', 'puntos hoy', 'points aujourd’hui');
  String pointsOnDay(String day) =>
      _p('punti, $day', 'points, $day', 'puntos, $day', 'points, $day');
  String get bonusOfToday => _p('di bonus oggi', 'bonus today',
      'de bonus hoy', 'de bonus aujourd’hui');
  String bonusOnDay(String day) => _p('di bonus, $day', 'bonus, $day',
      'de bonus, $day', 'de bonus, $day');
  String get versusAverage => _p('rispetto alla media', 'vs your average',
      'respecto a tu media', 'par rapport à ta moyenne');
  String get averageSame => _p('In linea con la media',
      'In line with your average', 'En línea con tu media',
      'Dans ta moyenne');
  String get atThisPace => _p('a questo ritmo', 'at this pace',
      'a este ritmo', 'à ce rythme');
  String dayVerdict(DayRating r) => switch (r) {
        DayRating.farAbove => _p('Giornata ottima', 'A great day',
            'Un día excelente', 'Une super journée'),
        DayRating.above => _p('Giornata buona', 'A good day',
            'Un buen día', 'Une bonne journée'),
        DayRating.usual => _p('Giornata nella norma', 'A usual day',
            'Un día normal', 'Une journée normale'),
        DayRating.below => _p('Giornata un po’ sottotono', 'A slightly slow day',
            'Un día algo flojo', 'Une journée un peu faible'),
        DayRating.farBelow => _p('Giornata sottotono', 'A slow day',
            'Un día flojo', 'Une journée faible'),
      };
  String get alertAverageBeaten => _p('Media superata', 'Average beaten',
      'Media superada', 'Moyenne dépassée');
  String alertAverageBeatenSub(String points, String avg) => _p(
      '$points punti oggi, la media è $avg',
      '$points points today, your average is $avg',
      '$points puntos hoy, tu media es $avg',
      '$points points aujourd’hui, ta moyenne est de $avg');
  String get chartPointsBonus => _p('Punti + bonus', 'Points + bonus',
      'Puntos + bonus', 'Points + bonus');
  String get chartBonus => 'Bonus';
  // Priorita' degli obiettivi nel tempo.
  String get chartPriority =>
      _p('Priorità', 'Priority', 'Prioridad', 'Priorité');
  String get priorityTop => _p(
      'La tua priorità nei giorni a schermo',
      'Your priority in the days shown',
      'Tu prioridad en los días en pantalla',
      'Ta priorité sur les jours affichés');
  String get priorityOthers =>
      _p('Altri obiettivi', 'Other goals', 'Otros objetivos', 'Autres objectifs');
  String get priorityEmptyTitle => _p(
      'Nessun punto per gli obiettivi',
      'No points for your goals yet',
      'Aún no hay puntos para tus objetivos',
      'Pas encore de points pour tes objectifs');
  String get priorityEmptyBody => _p(
      'Collega le task a un obiettivo: qui vedrai a quale dai più peso.',
      'Link tasks to a goal: here you’ll see which one you put first.',
      'Vincula tareas a un objetivo: aquí verás a cuál das más peso.',
      'Relie des tâches à un objectif : tu verras ici lequel passe en premier.');
  String get priorityInfo => _p(
      'Le percentuali sotto il grafico dividono i punti dati agli obiettivi nei giorni a schermo. Chi non ne ha ricevuti non compare. Una task collegata a più obiettivi vale per ciascuno.',
      'The percentages below the chart split the points given to your goals in the days shown. Goals that got none are left out. A task linked to several goals counts for each.',
      'Los porcentajes bajo el gráfico reparten los puntos dados a tus objetivos en los días en pantalla. Los que no recibieron ninguno no aparecen. Una tarea vinculada a varios objetivos cuenta para cada uno.',
      'Les pourcentages sous le graphique répartissent les points donnés à tes objectifs sur les jours affichés. Ceux qui n’en ont pas reçu n’apparaissent pas. Une tâche reliée à plusieurs objectifs compte pour chacun.');
  // Legenda "Come si legge": una riga per ogni segno del grafico.
  String get chartHowTo => _p('Come si legge', 'How to read it',
      'Cómo se lee', 'Comment le lire');
  String get guideLine => _p(
      'I tuoi punti giorno per giorno, o in media ogni 3 o 7: scegli in alto.',
      'Your points day by day, or averaged every 3 or 7: choose at the top.',
      'Tus puntos día a día, o la media de cada 3 o 7: elige arriba.',
      'Tes points jour par jour, ou en moyenne sur 3 ou 7 : choisis en haut.');
  String get guidePriority => _p(
      'Una curva per obiettivo: la sua quota dei punti dati agli obiettivi negli ultimi 7 giorni.',
      'One curve per goal: its share of the points given to your goals over the last 7 days.',
      'Una curva por objetivo: su parte de los puntos dados a tus objetivos en los últimos 7 días.',
      'Une courbe par objectif : sa part des points donnés à tes objectifs sur les 7 derniers jours.');
  String get guideAverage => _p(
      'La media delle 2 settimane prima di ogni giorno.',
      'The average of the 2 weeks before each day.',
      'La media de las 2 semanas anteriores a cada día.',
      'La moyenne des 2 semaines avant chaque jour.');
  String get guideEnv => _p(
      'Hai cambiato ambiente. Tocca il punto per vedere quale.',
      'You changed place. Tap the point to see which one.',
      'Cambiaste de entorno. Toca el punto para ver cuál.',
      'Tu as changé de lieu. Touche le point pour voir lequel.');
  String get guideCut => _p(
      'Giorni senza dati, esclusi dal grafico.',
      'Days without data, left out of the chart.',
      'Días sin datos, fuera del gráfico.',
      'Jours sans données, exclus du graphique.');
  String get guideWeek => _p(
      'Inizio settimana, solo nella vista Giorno.',
      'Start of the week, in the Day view only.',
      'Inicio de semana, solo en la vista Día.',
      'Début de semaine, seulement dans la vue Jour.');
  String get grainDay => _p('Giorno', 'Day', 'Día', 'Jour');
  String get grainThreeDays => _p('3 giorni', '3 days', '3 días', '3 jours');
  String get grainWeek => _p('Settimana', 'Week', 'Semana', 'Semaine');
  String get habitsPeriodNote => _p(
      'Ultime 2 settimane, rispetto alle 2 prima',
      'Last 2 weeks, compared with the 2 before',
      'Últimas 2 semanas, frente a las 2 anteriores',
      '2 dernières semaines, face aux 2 d’avant');
  // Card del bonus di oggi.
  String get bonusToday =>
      _p('Bonus di oggi', 'Today’s bonus', 'Bonus de hoy', 'Bonus du jour');
  String bonusActivePart(int n) =>
      _p('$n attivo', '$n active', '$n activo', '$n actif');
  String get bonusCarriers => _p('Task con bonus', 'Bonus tasks',
      'Tareas con bonus', 'Tâches avec bonus');
  String get bonusBrakes => _p('Task arrugginite', 'Rusted tasks',
      'Tareas oxidadas', 'Tâches rouillées');
  String bonusEarned(int n) =>
      _p('+$n guadagnati', '+$n earned', '+$n ganados', '+$n gagnés');
  String bonusLost(int pct) => _p('−$pct% del bonus', '−$pct% of the bonus',
      '−$pct% del bonus', '−$pct % du bonus');
  String get bonusNoCarriers => _p(
      'Il bonus parte da 3 giorni di fila.',
      'The bonus starts at 3 days in a row.',
      'El bonus empieza con 3 días seguidos.',
      'Le bonus commence à 3 jours d’affilée.');
  String get bonusNoBrakes => _p(
      'Niente ruggine: bonus pieno.',
      'No rust: full bonus.',
      'Sin óxido: bonus completo.',
      'Pas de rouille : bonus complet.');
  String inARow(int n) =>
      _p('$n di fila', '$n in a row', '$n seguidas', '$n d’affilée');
  String cleanAfter(int n) => _p('$n di fila e torna pulita',
      '$n in a row to clean it', '$n seguidas y queda limpia',
      '$n d’affilée pour nettoyer');
  String showAllCount(int n) => _p('Mostra tutte ($n)', 'Show all ($n)',
      'Mostrar todas ($n)', 'Tout afficher ($n)');
  String get showLess =>
      _p('Mostra meno', 'Show less', 'Mostrar menos', 'Afficher moins');
  // Lista delle abitudini.
  String get yourHabits =>
      _p('Le tue abitudini', 'Your habits', 'Tus hábitos', 'Tes habitudes');
  String get habitsRecover => _p(
      'Da recuperare',
      'Need attention',
      'Por recuperar',
      'À rattraper');
  String get habitsGrowing =>
      _p('In crescita', 'Growing', 'En alza', 'En progrès');
  String get habitsFalling => _p('In calo', 'Dropping', 'En baja', 'En baisse');
  String get habitsStable => _p('Stabili', 'Steady', 'Estables', 'Stables');
  String get habitsFresh => _p(
      'Ancora pochi dati',
      'Not enough data yet',
      'Aún hay pocos datos',
      'Pas encore assez de données');
  String get noHabitsTitle => _p('Nessuna abitudine qui', 'No habits here',
      'Ningún hábito aquí', 'Aucune habitude ici');
  String get noHabitsBody => _p(
      'Aggiungi una task a questo ambiente o al Core.',
      'Add a task to this place or to the Core.',
      'Añade una tarea a este entorno o al Core.',
      'Ajoute une tâche à ce lieu ou au Core.');
  String avgOnTarget(String avg, String target) => _p(
      'media $avg, target $target', 'avg $avg, target $target',
      'media $avg, obj. $target', 'moy. $avg, obj. $target');
  String timesPct(int pct) => _p('$pct% delle volte', '$pct% of the time',
      '$pct% de las veces', '$pct % du temps');
  String cleanDays(int n) => _p(
      '${n == 1 ? '1 giorno pulito' : '$n giorni puliti'}',
      '${n == 1 ? '1 clean day' : '$n clean days'}',
      '${n == 1 ? '1 día limpio' : '$n días limpios'}',
      '${n == 1 ? '1 jour sans craquer' : '$n jours sans craquer'}');
  // Dettaglio di un'abitudine.
  String get backLabel => _p('Indietro', 'Back', 'Atrás', 'Retour');
  String get whereBest => _p('Dove ti riesce meglio', 'Where it goes best',
      'Dónde te va mejor', 'Où ça marche le mieux');
  String timesOf(int total) => _p('volte su $total previste',
      'times out of $total planned', 'veces de $total previstas',
      'fois sur $total prévues');
  String weeksOf(int total) => _p('settimane su $total', 'weeks out of $total',
      'semanas de $total', 'semaines sur $total');
  String sinceDay(String d) => _p('Dal $d a oggi', 'From $d to today',
      'Del $d a hoy', 'Du $d à aujourd’hui');
  String get dayDone => _p('Fatta', 'Done', 'Hecha', 'Faite');
  String get dayKept => _p('Intatta', 'Kept', 'Intacta', 'Intacte');
  String get dayMissed => _p('Saltata', 'Missed', 'Saltada', 'Manquée');
  String get dayBroken => _p('Infranta', 'Broken', 'Rota', 'Rompue');
  String get dayNotPlanned =>
      _p('Non prevista', 'Not planned', 'No prevista', 'Pas prévue');
  String get byWeekday => _p('Per giorno della settimana', 'By day of the week',
      'Por día de la semana', 'Par jour de la semaine');
  String worstWeekday(String d) => _p('Il giorno più difficile è $d',
      'The hardest day is $d', 'El día más difícil es $d',
      'Le jour le plus difficile est $d');
  String ofCount(int a, int b) =>
      _p('$a su $b', '$a of $b', '$a de $b', '$a sur $b');
  String peakIn(int days) => _p(
      '${days == 1 ? 'Domani' : 'Fra $days giorni'} sei al picco: è quando resistere vale di più.',
      'You peak ${days == 1 ? 'tomorrow' : 'in $days days'}: that’s when holding on counts most.',
      '${days == 1 ? 'Mañana' : 'En $days días'} llegas al pico: es cuando más vale resistir.',
      '${days == 1 ? 'Demain' : 'Dans $days jours'}, c’est le pic : le moment où tenir compte le plus.');
  String get peakNow => _p(
      'Sei al picco: resistere oggi vale il massimo.',
      'You’re at the peak: holding on counts most today.',
      'Estás en el pico: hoy resistir vale más que nunca.',
      'C’est le pic : tenir aujourd’hui compte plus que jamais.');
  String get peakPassed => _p(
      'Il picco è passato: ogni giorno pesa un po’ meno.',
      'The peak is behind you: each day counts a little less.',
      'El pico ya pasó: cada día pesa un poco menos.',
      'Le pic est passé : chaque jour pèse un peu moins.');
  String bellChartLabel(int day, int peak) => _p(
      'Curva dei punti: oggi giorno $day, picco al giorno $peak',
      'Points curve: today is day $day, peak at day $peak',
      'Curva de puntos: hoy día $day, pico en el día $peak',
      'Courbe des points : aujourd’hui jour $day, pic au jour $peak');
  String bellToday(int n) =>
      _p('oggi, $n', 'today, $n', 'hoy, $n', 'aujourd’hui, $n');
  String bellPeak(int n) => _p('picco, $n', 'peak, $n', 'pico, $n', 'pic, $n');
  String get yourRuns => _p('Le tue serie, in giorni', 'Your runs, in days',
      'Tus rachas, en días', 'Tes séries, en jours');
  String get runCurrent =>
      _p('In corso', 'Current', 'En curso', 'En cours');
  String runUntil(String d) =>
      _p('Fino al $d', 'Until $d', 'Hasta el $d', 'Jusqu’au $d');
  String get nextMilestones => _p('Prossimi traguardi', 'Next milestones',
      'Próximas metas', 'Prochaines étapes');
  String get milestonePeak => _p('Picco dei punti', 'Points peak',
      'Pico de puntos', 'Pic des points');
  String get milestoneBeatLast => _p('Battere l’ultima serie',
      'Beat your last run', 'Superar la última racha',
      'Battre la dernière série');
  String get milestoneEnd => _p(
      'Fine dell’astinenza',
      'End of abstinence',
      'Fin de la abstinencia',
      'Fin de l’abstinence');
  String inDays(int n) => _p(n == 1 ? 'domani' : 'fra $n giorni',
      n == 1 ? 'tomorrow' : 'in $n days', n == 1 ? 'mañana' : 'en $n días',
      n == 1 ? 'demain' : 'dans $n jours');
  String get onTodayBonus => _p('Sul bonus di oggi', 'On today’s bonus',
      'En el bonus de hoy', 'Sur le bonus du jour');
  String get factBrings => _p('Porta', 'Brings', 'Aporta', 'Apporte');
  String get factTakes => _p('Toglie', 'Takes away', 'Quita', 'Enlève');
  String get factStreak => _p('Serie', 'Streak', 'Racha', 'Série');
  String get factHealth => _p('Salute', 'Health', 'Salud', 'Santé');
  String get factClean =>
      _p('Per ripulirla', 'To clean it', 'Para limpiarla', 'Pour la nettoyer');
  String get taskSheetLabel => _p('Apri la task', 'Open the task',
      'Abrir la tarea', 'Ouvrir la tâche');
  String variantsMergedNote(int n) => _p(
      'Somma le $n varianti di questa abitudine.',
      'Combines the $n variants of this habit.',
      'Une las $n variantes de este hábito.',
      'Regroupe les $n variantes de cette habitude.');

  // --- wizard creazione (condiviso task_wizard / first_run) ---
  String taskCreated(String name) => _p('Task creata: $name',
      'Task created: $name', 'Tarea creada: $name', 'Tâche créée : $name');
  String get wizStepRecognition => _p(
      'Nome e icona',
      'Name and icon',
      'Nombre e icono',
      'Nom et icône');
  String get wizStepDuration =>
      _p('Durata', 'Duration', 'Duración', 'Durée');
  String get wizStepCriteria =>
      _p('Criteri', 'Criteria', 'Criterios', 'Critères');
  String get wizStepType => _p('Tipologia', 'Type', 'Tipo', 'Type');
  String get wizSubRecognition => _p(
      'Falla riconoscere a colpo d’occhio.',
      'Make it easy to spot.',
      'Que se reconozca de un vistazo.',
      'Pour la reconnaître d’un coup d’œil.');
  String get wizSubDuration => _p(
      'Scegli i giorni e l’orario.',
      'Choose the days and time.',
      'Elige los días y el horario.',
      'Choisis les jours et l’horaire.');
  String get wizSubCriteria => _p(
      'Più requisiti aggiungi, più è impegnativa.',
      'The more you add, the harder it gets.',
      'Cuantos más añadas, más exigente será.',
      'Plus tu en ajoutes, plus elle est exigeante.');
  String get wizSubType => _p(
      'Scegli come segnarla ogni giorno.',
      'Choose how to log it each day.',
      'Elige cómo registrarla cada día.',
      'Choisis comment la noter chaque jour.');
  String get createTask =>
      _p('Crea la task', 'Create task', 'Crear tarea', 'Créer la tâche');
  String get continueLabel =>
      _p('Continua', 'Continue', 'Continuar', 'Continuer');
  String get name => _p('Nome', 'Name', 'Nombre', 'Nom');
  String get nameHint => _p('Studio, Allenamento, Sveglia...',
      'Study, Workout, Alarm...', 'Estudio, Entreno, Despertar...',
      'Étude, Entraînement, Réveil...');
  String get icon => _p('ICONA', 'ICON', 'ICONO', 'ICÔNE');
  String get addCriterion => _p('Aggiungi criterio', 'Add criterion',
      'Añadir criterio', 'Ajouter un critère');
  String get kindComplete =>
      _p('Completa', 'Complete', 'Completa', 'Complète');
  String get kindCompleteSub => _p('Fatto / non fatto', 'Done / not done',
      'Hecho / no hecho', 'Fait / pas fait');
  String get kindMeasure => _p('Misura', 'Measure', 'Medida', 'Mesure');
  String get kindMeasureSub => _p('Quantità al giorno', 'Amount per day',
      'Cantidad al día', 'Quantité par jour');
  String get kindMaintain => _p('Mantieni', 'Maintain', 'Mantén', 'Maintenir');
  String get kindMaintainSub => _p(
      'Vale finché non la infrangi',
      'Counts until you break it',
      'Vale hasta que la rompes',
      'Compte tant que tu la respectes');
  String get kindAbstinence =>
      _p('Astinenza', 'Abstinence', 'Abstinencia', 'Abstinence');
  String get kindAbstinenceSub => _p(
      'Conta i giorni senza ricadute',
      'Counts days without a relapse',
      'Cuenta los días sin recaídas',
      'Compte les jours sans rechute');
  String get kindCompleteDesc => _p(
      'Fatta o non fatta, senza vie di mezzo.',
      'Done or not done, nothing in between.',
      'Hecha o no hecha, sin término medio.',
      'Faite ou pas faite, sans entre-deux.');
  String get kindMeasureDesc => _p(
      'Conta quanto fai: ore, pagine, chilometri.',
      'Count how much you do: hours, pages, miles.',
      'Cuenta cuánto haces: horas, páginas, kilómetros.',
      'Compte ce que tu fais : heures, pages, kilomètres.');
  String get kindMaintainDesc => _p(
      'Parte già completata. Se infrangi un criterio, la giornata è persa.',
      'It starts as done. Break one of the criteria and the day is lost.',
      'Empieza completada. Si incumples un criterio, pierdes el día.',
      'Elle commence validée. Si tu enfreins un critère, la journée est perdue.');
  String get kindAbstinenceDesc => _p(
      'Ogni giorno pulito conta, soprattutto nella fase critica iniziale. Scegli quanto dura.',
      'Every clean day counts, especially in the critical early phase. Choose how long it lasts.',
      'Cada día limpio cuenta, sobre todo en la fase crítica inicial. Elige cuánto dura.',
      'Chaque jour sans craquer compte, surtout pendant la phase critique du début. Choisis sa durée.');
  String get rewardSystem => _p(
      'COME CRESCONO I PUNTI',
      'HOW POINTS GROW',
      'CÓMO CRECEN LOS PUNTOS',
      'COMMENT MONTENT LES POINTS');
  String get rewardLinear => _p('Lineare', 'Linear', 'Lineal', 'Linéaire');
  String get rewardLinearSub => _p(
      'Fatica costante',
      'Steady effort',
      'Esfuerzo constante',
      'Effort constant');
  String get rewardExp =>
      _p('Esponenziale', 'Exponential', 'Exponencial', 'Exponentielle');
  String get rewardExpSub => _p(
      'Fatica crescente',
      'Growing effort',
      'Esfuerzo creciente',
      'Effort croissant');
  String get rewardLinearDesc => _p(
      'Ogni unità vale uguale. Per quando continuare non pesa, come uscire con gli amici.',
      'Every unit is worth the same. For things that don’t get harder, like seeing friends.',
      'Cada unidad vale lo mismo. Para lo que no cansa más al seguir, como salir con amigos.',
      'Chaque unité vaut autant. Pour ce qui ne devient pas plus dur, comme sortir entre amis.');
  String get rewardExpDesc => _p(
      'Ogni unità vale più della precedente. Per quando la fatica cresce, come le ore di studio.',
      'Each unit is worth more than the last. For things that get harder, like hours of study.',
      'Cada unidad vale más que la anterior. Para lo que cansa cada vez más, como las horas de estudio.',
      'Chaque unité vaut plus que la précédente. Pour ce qui devient plus dur, comme les heures d’étude.');
  String get dailyTarget => _p('Target giornaliero', 'Daily target',
      'Objetivo diario', 'Objectif quotidien');
  String get targetHint =>
      _p('es. 40, 5, 3...', 'e.g. 40, 5, 3...', 'ej. 40, 5, 3...', 'ex. 40, 5, 3...');
  String get criticalPhase =>
      _p('FASE CRITICA', 'CRITICAL PHASE', 'FASE CRÍTICA', 'PHASE CRITIQUE');
  String get phaseShort => _p('Breve', 'Short', 'Corta', 'Courte');
  String get phaseMedium => _p('Media', 'Medium', 'Media', 'Moyenne');
  String get phaseLong => _p('Lunga', 'Long', 'Larga', 'Longue');

  // --- codipendenza ---
  String get tfFixed => _p(
      'Orario fisso',
      'Fixed time',
      'Horario fijo',
      'Horaire fixe');
  String get tfFixedSub => _p(
      'Scegli tu giorni e ore',
      'You choose days and hours',
      'Tú eliges días y horas',
      'Tu choisis jours et heures');
  String get tfCodep => _p(
      'Dopo un’altra task',
      'After another task',
      'Después de otra tarea',
      'Après une autre tâche');
  String get tfCodepSub => _p(
      'Si sblocca quando la completi',
      'Unlocks when you finish it',
      'Se desbloquea al completarla',
      'Se débloque quand tu la finis');
  String get codepTrigger => _p(
      'DOPO QUALE TASK',
      'AFTER WHICH TASK',
      'DESPUÉS DE QUÉ TAREA',
      'APRÈS QUELLE TÂCHE');
  String get codepTriggerHint => _p(
      'Quando la completi, si sblocca questa.',
      'Finishing it unlocks this one.',
      'Al completarla se desbloquea esta.',
      'La terminer débloque celle-ci.');
  String get codepWindow => _p(
      'TEMPO A DISPOSIZIONE',
      'TIME YOU HAVE',
      'TIEMPO DISPONIBLE',
      'TEMPS DISPONIBLE');
  String get codepDaysLabel => _p('GIORNI', 'DAYS', 'DÍAS', 'JOURS');
  String get codepDaysHint => _p(
      'Solo nei giorni in cui c’è anche l’altra task.',
      'Only on days when the other task is planned.',
      'Solo los días en que también toca la otra tarea.',
      'Seulement les jours où l’autre tâche est prévue.');
  String get triggerNeededByDependent => _p(
      'Un’altra task qui dipende da questa.',
      'Another task here depends on this one.',
      'Otra tarea de aquí depende de esta.',
      'Une autre tâche ici dépend de celle-ci.');
  String triggerAutoAdded(String name) => _p(
      'Aggiunta anche «$name», che la sblocca',
      'Also added “$name”, which unlocks it',
      'También se añadió «$name», que la desbloquea',
      '« $name » ajoutée aussi, car elle la débloque');
  String get codepNoTriggers => _p(
      'Prima serve un’altra task, di tipo Completa o Misura.',
      'You need another task first, of type Complete or Measure.',
      'Primero hace falta otra tarea, de tipo Completa o Medida.',
      'Il faut d’abord une autre tâche, de type Complète ou Mesure.');
  String get codepNoTriggersYet => _p(
      'Prima serve la task da completare: creala ora, poi torni qui.',
      'You need the task that comes first: create it now, then come back here.',
      'Primero hace falta la otra tarea: créala ahora y luego vuelves aquí.',
      'Il faut d’abord l’autre tâche : crée-la maintenant, puis reviens ici.');
  String get codepCreateTrigger => _p('Crea una nuova task', 'Create a new task',
      'Crear una tarea nueva', 'Créer une nouvelle tâche');
  String codepCreatingTrigger(String dependent) => _p(
      'Questa task sbloccherà «$dependent». Quando hai finito torni lì.',
      'This task will unlock “$dependent”. You’ll go back there when you’re done.',
      'Esta tarea desbloqueará «$dependent». Al terminar vuelves allí.',
      'Cette tâche débloquera « $dependent ». À la fin, tu y reviens.');
  String codepPlacementHint(String trigger) => _p(
      'Vedi solo i posti in cui c’è «$trigger»: altrove non si sbloccherebbe.',
      'You only see places that have “$trigger”: anywhere else it wouldn’t unlock.',
      'Solo ves los sitios donde está «$trigger»: en otros no se desbloquearía.',
      'Tu ne vois que les lieux où il y a « $trigger » : ailleurs, elle ne se débloquerait pas.');
  String codepDesc(String trigger, String window) => _p(
      'Si apre quando completi «$trigger». Tempo per farla: $window. Se «$trigger» non è prevista, non conta.',
      'Opens when you finish “$trigger”. Time to do it: $window. If “$trigger” isn’t planned, it doesn’t count.',
      'Se abre al completar «$trigger». Tiempo para hacerla: $window. Si «$trigger» no toca, no cuenta.',
      'S’ouvre quand tu finis « $trigger ». Temps pour la faire : $window. Si « $trigger » n’est pas prévue, elle ne compte pas.');
  String winMinutes(int m) => _p('$m min', '$m min', '$m min', '$m min');
  String winHours(int h) => _p('${h}h', '${h}h', '${h}h', '${h}h');
  String codepWaiting(String trigger) => _p('In attesa di $trigger',
      'Waiting for $trigger', 'Esperando $trigger', 'En attente de $trigger');
  String codepOpenUntil(String time) => _p(
      'Aperta fino alle $time',
      'Open until $time',
      'Abierta hasta las $time',
      'Ouverte jusqu’à $time');
  /// Timer compatto della finestra aperta (entra anche nelle card strette).
  String codepTimer(String left, String time) => '$left · $time';
  String get codepUnlocked => _p('Sbloccata oggi', 'Unlocked today',
      'Desbloqueada hoy', 'Débloquée aujourd’hui');
  String get winNoLimit =>
      _p('Nessun limite', 'No limit', 'Sin límite', 'Sans limite');
  String get winNoLimitSub => _p('Fino a fine giornata', 'Until end of day',
      'Hasta el final del día', 'Jusqu’à la fin de la journée');
  String get winFixedEnd => _p('Entro un orario', 'By a set time',
      'Antes de una hora', 'Avant une heure');
  String get winFixedEndSub => _p(
      'Scade sempre alla stessa ora',
      'Always ends at the same time',
      'Termina siempre a la misma hora',
      'Se termine toujours à la même heure');
  String get winDeadline =>
      _p('Scade alle', 'Ends at', 'Termina a las', 'Se termine à');
  String winDeadlineNote(String trigger, String time) => _p(
      'Se alle $time non hai ancora fatto «$trigger», anche questa è persa.',
      'If “$trigger” isn’t done by $time, this one is missed too.',
      'Si a las $time aún no has hecho «$trigger», esta también se pierde.',
      'Si « $trigger » n’est pas faite à $time, celle-ci est manquée aussi.');
  String winUntil(String time) => _p('fino alle $time', 'until $time',
      'hasta las $time', 'jusqu’à $time');
  String get winUntilEod => _p('fino a fine giornata', 'until end of day',
      'hasta el final del día', 'jusqu’à la fin de la journée');

  // --- pacchetti (habit pack) ---
  String get packsSection => _p('Pacchetti', 'Packs', 'Paquetes', 'Packs');
  String get packPreview =>
      _p('Anteprima', 'Preview', 'Vista previa', 'Aperçu');
  String get packContains => _p('COSA CONTIENE', 'WHAT IT CONTAINS',
      'QUÉ CONTIENE', 'CE QU’IL CONTIENT');
  String get packAdd => _p('Aggiungi il pacchetto', 'Add this pack',
      'Añadir el paquete', 'Ajouter le pack');
  String packAdded(String name) => _p('"$name" aggiunto', '"$name" added',
      '"$name" añadido', '"$name" ajouté');
  String get packPaused => _p('Sospeso', 'Paused', 'En pausa', 'En pause');
  String packTaskCount(int n) => _p(
      '$n task nel pacchetto',
      '$n task${n == 1 ? '' : 's'} in the pack',
      '$n tarea${n == 1 ? '' : 's'} en el paquete',
      '$n tâche${n == 1 ? '' : 's'} dans le pack');
  String get packRemoveTitle => _p('Rimuovere il pacchetto?', 'Remove pack?',
      '¿Quitar el paquete?', 'Retirer le pack ?');
  String packRemoveBody(String name) => _p(
      'Elimini "$name" e tutte le sue task. L\'operazione non si puo\' annullare.',
      'This removes "$name" and all its tasks. This cannot be undone.',
      'Elimina "$name" y todas sus tareas. No se puede deshacer.',
      'Cela supprime "$name" et toutes ses tâches. Action irréversible.');
  String get packRemoveConfirm => _p('Rimuovi pacchetto', 'Remove pack',
      'Quitar paquete', 'Retirer le pack');
  String packRemoved(String name) => _p('"$name" rimosso', '"$name" removed',
      '"$name" eliminado', '"$name" retiré');
  String get packTaskLocked => _p(
      'Task di un pacchetto: si gestisce da Places.',
      'Pack task: managed from Places.',
      'Tarea de un paquete: se gestiona en Places.',
      'Tâche d’un pack : gérée depuis Places.');

  // --- upgrade scriptato dei pack ---
  String get packUpgradeKicker => _p('UPGRADE GUIDATO', 'GUIDED UPGRADE',
      'MEJORA GUIADA', 'AMÉLIORATION GUIDÉE');
  String get packWhatChanges => _p('COSA CAMBIA', 'WHAT CHANGES',
      'QUÉ CAMBIA', 'CE QUI CHANGE');
  String get packNoChange => _p('Stesso impianto, un livello in piu\'.',
      'Same setup, one level up.', 'Mismo esquema, un nivel más.',
      'Même structure, un niveau de plus.');
  String get packUpgradeApply => _p('Applica upgrade', 'Apply upgrade',
      'Aplicar mejora', 'Appliquer l’amélioration');
  String packToNumber(double target) => _p(
      'Da "fatto/non fatto" a numero: target ${_n(target)}',
      'From done/not-done to a number: target ${_n(target)}',
      'De "hecho/no hecho" a número: objetivo ${_n(target)}',
      'De "fait/pas fait" à un nombre : objectif ${_n(target)}');
  String packTargetChange(String from, String to) => _p('Target: $from → $to',
      'Target: $from → $to', 'Objetivo: $from → $to', 'Objectif : $from → $to');
  String packWindowChange(String from, String to) => _p('Finestra: $from → $to',
      'Window: $from → $to', 'Ventana: $from → $to', 'Fenêtre : $from → $to');
  String packNewRequirements(String reqs) => _p('Nuovi requisiti: $reqs',
      'New requirements: $reqs', 'Nuevos requisitos: $reqs',
      'Nouvelles exigences : $reqs');
  String packFrequencyChange(int from, int to) => _p(
      'Frequenza: $from → $to giorni a settimana',
      'Frequency: $from → $to days per week',
      'Frecuencia: $from → $to días por semana',
      'Fréquence : $from → $to jours par semaine');
  String _n(double v) => v % 1 == 0 ? v.toStringAsFixed(0) : '$v';

  // --- first run (onboarding guidato) ---
  List<String> get frTagsComplete => _p3(
      ['Sveglia', 'Medicina', 'Stretching'],
      ['Alarm', 'Medicine', 'Stretching'],
      ['Despertar', 'Medicina', 'Estiramiento'],
      ['Réveil', 'Médicament', 'Étirements']);
  List<String> get frTagsMeasure => _p3(
      ['Studio', 'Lettura', 'Corsa'],
      ['Study', 'Reading', 'Running'],
      ['Estudio', 'Lectura', 'Correr'],
      ['Étude', 'Lecture', 'Course']);

  List<String> _p3(List<String> it, List<String> en,
      [List<String>? es, List<String>? fr]) {
    switch (lang) {
      case AppLang.it:
        return it;
      case AppLang.en:
        return en;
      case AppLang.es:
        return es ?? en;
      case AppLang.fr:
        return fr ?? en;
    }
  }

  // --- evolution & review ---
  String get close => _p('Chiudi', 'Close', 'Cerrar', 'Fermer');
  String get confirm => _p('Conferma', 'Confirm', 'Confirmar', 'Confirmer');
  String get skip => _p('Salta', 'Skip', 'Saltar', 'Passer');
  String requirementN(int n) => _p('Requisito $n', 'Requirement $n',
      'Requisito $n', 'Exigence $n');
  String get conditionHint =>
      _p('condizione...', 'condition...', 'condición...', 'condition...');
  String get levelDown => _p('Scendi di livello (-1)', 'Level down (-1)',
      'Bajar de nivel (-1)', 'Descendre d’un niveau (-1)');
  String get levelDownAction => _p('Scendi di livello', 'Level down',
      'Bajar de nivel', 'Descendre d’un niveau');
  String get levelDownRestoreNote => _p(
      'Tornano criteri, tipo e orario del livello precedente.',
      'Criteria, type and time go back to the previous level.',
      'Vuelven los criterios, el tipo y el horario del nivel anterior.',
      'Les critères, le type et l’horaire du niveau précédent reviennent.');
  String get levelDownNoHistory => _p(
      'Cambia solo il livello: del precedente non c’è altro di salvato.',
      'Only the level changes: nothing else was saved from the previous one.',
      'Solo cambia el nivel: no hay nada más guardado del anterior.',
      'Seul le niveau change : rien d’autre n’a été gardé du précédent.');
  String get levelUpAction =>
      _p('Sali di livello', 'Level up', 'Subir de nivel', 'Monter de niveau');
  String get consolidate =>
      _p('Consolida', 'Consolidate', 'Consolidar', 'Consolider');
  String get reviewTitle => _p(
      'Rivedi ieri',
      'Review yesterday',
      'Revisar ayer',
      'Revoir hier');
  String get reviewExplain => _p(
      'Le correzioni valgono come fatte ieri: possono salvare una streak o spezzarla.',
      'Changes count as if made yesterday: they can save a streak or break it.',
      'Los cambios cuentan como hechos ayer: pueden salvar una racha o romperla.',
      'Les corrections comptent comme faites hier : elles peuvent sauver une série ou la casser.');
  String reviewYesterday(String original) => _p(
      'Ieri $original → ora',
      'Yesterday $original → now',
      'Ayer $original → ahora',
      'Hier $original → maintenant');
  String get confirmReview => _p(
      'Conferma',
      'Confirm',
      'Confirmar',
      'Confirmer');
  String get statusIntact => _p('Intatta', 'Intact', 'Intacta', 'Intacte');
  String get statusCompromised => _p(
      'Infranta',
      'Broken',
      'Incumplida',
      'Rompue');
  String get statusClean => _p(
      'Pulito',
      'Clean',
      'Limpio',
      'Sans craquer');
  String get statusDone => _p('Fatto', 'Done', 'Hecho', 'Fait');
  String get statusNotDone =>
      _p('Non fatto', 'Not done', 'No hecho', 'Pas fait');

  // --- places & place wizard ---
  String get emptyHub => _p(
      'Disattiva l’ambiente',
      'Turn off this place',
      'Desactivar el entorno',
      'Désactiver le lieu');
  String get noActiveEnv => _p(
      'Nessun ambiente attivo: resta solo il Core',
      'No active place: only the Core is on',
      'Ningún entorno activo: solo queda el Core',
      'Aucun lieu actif : seul le Core reste');
  String get hubNote => _p(
      'Un ambiente alla volta: se ne attivi uno, l’altro si spegne.',
      'One place at a time: turning one on turns the other off.',
      'Un entorno a la vez: al activar uno, el otro se apaga.',
      'Un lieu à la fois : en activer un désactive l’autre.');
  String get active => _p('Attivo', 'Active', 'Activo', 'Actif');
  String placeLoad(int load, bool core) => _p(
      '$load task · Core ${core ? "attivo" : "spento"}',
      '$load tasks · Core ${core ? "on" : "off"}',
      '$load tareas · Core ${core ? "activo" : "apagado"}',
      '$load tâches · Core ${core ? "activé" : "désactivé"}');
  String get createEnv => _p(
      'Crea un ambiente',
      'Create a place',
      'Crear un entorno',
      'Créer un lieu');
  String get noEnvironments => _p(
      'Nessun ambiente',
      'No places',
      'Sin entornos',
      'Aucun lieu');
  String activeEnv(String name) => _p(
      'Ambiente attivo: $name',
      'Active place: $name',
      'Entorno activo: $name',
      'Lieu actif : $name');
  String envCreated(String name) => _p(
      'Ambiente creato: $name',
      'Place created: $name',
      'Entorno creado: $name',
      'Lieu créé : $name');
  String get envUpdated => _p(
      'Ambiente aggiornato',
      'Place updated',
      'Entorno actualizado',
      'Lieu mis à jour');
  String get pwStepLoad => _p(
      'Task',
      'Tasks',
      'Tareas',
      'Tâches');
  String get pwSub2Recog => _p(
      'Dove sei o che periodo è: casa, ufficio, vacanza.',
      'Where you are or what period it is: home, office, holiday.',
      'Dónde estás o qué periodo es: casa, oficina, vacaciones.',
      'Où tu es ou quelle période : maison, bureau, vacances.');
  String get pwSub2Load => _p(
      'Scegli le task da fare qui.',
      'Choose the tasks to do here.',
      'Elige las tareas para hacer aquí.',
      'Choisis les tâches à faire ici.');
  String get createEnvironment => _p(
      'Crea l’ambiente',
      'Create place',
      'Crear el entorno',
      'Créer le lieu');
  String get envName => _p(
      'Nome dell’ambiente',
      'Place name',
      'Nombre del entorno',
      'Nom du lieu');
  String get envNameHint => _p('Sede - Trento, Casa, In viaggio...',
      'Office - Trento, Home, Traveling...', 'Oficina - Trento, Casa, De viaje...',
      'Bureau - Trento, Maison, En voyage...');
  String get coreSession => 'Core session';
  String get wizStepPlacement => _p('Dove', 'Where', 'Dónde', 'Où');
  String get wizSubPlacement => _p(
      'Mettila nel Core o in un ambiente. Puoi cambiare dopo.',
      'Put it in the Core or in a place. You can change it later.',
      'Ponla en el Core o en un entorno. Puedes cambiarlo luego.',
      'Mets-la dans le Core ou dans un lieu. Modifiable plus tard.');
  String get placeToCoreCaption => _p(
      'Sempre attiva, in ogni ambiente.',
      'Always on, in every place.',
      'Siempre activa, en todos los entornos.',
      'Toujours active, dans tous les lieux.');
  String get placeEnvironments => _p(
      'Ambienti',
      'Places',
      'Entornos',
      'Lieux');
  String get placeNoneHint => _p(
      'Puoi anche decidere dopo: la trovi tra le task.',
      'You can also decide later: it’ll be in your tasks.',
      'También puedes decidirlo luego: estará en tus tareas.',
      'Tu peux aussi décider plus tard : elle sera dans tes tâches.');
  String get tasksInEnv => _p(
      'Task nell’ambiente',
      'Tasks in this place',
      'Tareas del entorno',
      'Tâches de ce lieu');
  String get fromCore =>
      _p('Dal Core', 'From the Core', 'Del Core', 'Du Core');
  String get windowFailed =>
      _p('Fallita', 'Missed', 'Fallida', 'Manquée');
  // --- gruppi della vista "tutte" ---
  String get groupWaiting =>
      _p('In attesa', 'Waiting', 'En espera', 'En attente');
  String get groupDone => _p('Completate oggi', 'Done today', 'Hechas hoy',
      'Faites aujourd’hui');
  String get groupFailed =>
      _p('Fallite oggi', 'Missed today', 'Fallidas hoy', 'Manquées aujourd’hui');
  // --- avvisi per meccaniche "nascoste" (banner) ---
  String flashLevelUp(String n) => _p('$n è salita di livello',
      '$n leveled up', '$n subió de nivel', '$n a gagné un niveau');
  String flashLevelDown(String n) => _p('$n è scesa di livello',
      '$n dropped a level', '$n bajó de nivel', '$n a perdu un niveau');
  String flashUpgradeReady(String n) => _p('$n è pronta per l’upgrade',
      '$n is ready to upgrade', '$n lista para mejorar', '$n prête à évoluer');
  String flashUnlocked(int k) => _p(
      k == 1 ? 'Sbloccata 1 task collegata' : 'Sbloccate $k task collegate',
      k == 1 ? '1 linked task unlocked' : '$k linked tasks unlocked',
      k == 1 ? '1 tarea vinculada desbloqueada' : '$k tareas vinculadas desbloqueadas',
      k == 1 ? '1 tâche liée débloquée' : '$k tâches liées débloquées');
  // --- avvisi attivi sui progressi (issue 47) ---
  String alertRustUp(String? worst) => worst == null
      ? _p('Ruggine in aumento', 'Rust is rising', 'El óxido aumenta',
          'La rouille augmente')
      : _p('Ruggine in aumento: $worst', 'Rust rising: $worst',
          'Óxido en aumento: $worst', 'Rouille en hausse : $worst');
  String get alertRustDown => _p('Ruggine in calo', 'Rust is going down',
      'El óxido baja', 'La rouille diminue');
  String get alertRustClean => _p(
      'Niente ruggine: bonus pieno',
      'No rust: full bonus',
      'Sin óxido: bonus completo',
      'Plus de rouille : bonus complet');
  String get alertRustAbsorbed => _p(
      'Hai margine: il bonus resta pieno',
      'You have a buffer: still full bonus',
      'Tienes margen: el bonus sigue completo',
      'Tu as de la marge : bonus toujours complet');
  String alertBonusPaused(int p) => _p('Bonus in pausa: $p%',
      'Bonus paused: $p%', 'Bonus en pausa: $p%', 'Bonus en pause : $p %');
  String alertBonusWas(int now, int was) => _p('Bonus attivo +$now% (era +$was%)',
      'Active bonus +$now% (was +$was%)', 'Bonus activo +$now% (era +$was%)',
      'Bonus actif +$now % (avant +$was %)');
  String alertBonusUp(int p) => _p('Bonus in aumento: +$p%',
      'Bonus rising: +$p%', 'Bonus en aumento: +$p%', 'Bonus en hausse : +$p %');
  String alertBonusDown(int p) => _p('Bonus in calo: +$p%',
      'Bonus dropping: +$p%', 'Bonus en descenso: +$p%',
      'Bonus en baisse : +$p %');
  String alertBonusDelta(int d) {
    final v = d > 0 ? '+$d' : '$d';
    return _p('$v punti di bonus', '$v bonus points', '$v puntos de bonus',
        '$v points de bonus');
  }

  String alertRecordDayStreak(int n) => _p('Record: $n giorni pieni di fila',
      'Record: $n full days in a row', 'Récord: $n días completos seguidos',
      'Record : $n jours complets d’affilée');
  String alertRecordTaskStreak(String name, int n) => _p(
      'Record: $name, streak di $n', 'Record: $name, $n streak',
      'Récord: $name, racha de $n', 'Record : $name, série de $n');
  String alertRecordWas(int n) => _p('Il precedente era $n', 'Previous best: $n',
      'El anterior era $n', 'Le précédent était $n');
  String alertRecordScore(int p) => _p('Record: miglior giornata, $p%',
      'Record: best day ever, $p%', 'Récord: mejor día, $p%',
      'Record : meilleure journée, $p %');
  String alertRecordScoreWas(int p) => _p('Il precedente era $p%',
      'Previous best: $p%', 'El anterior era $p%', 'Le précédent était $p %');
  String alertRecordCount(int n) => _p('Record: $n task completate oggi',
      'Record: $n tasks done today', 'Récord: $n tareas hechas hoy',
      'Record : $n tâches faites aujourd’hui');
  String alertRecordCountWas(int n) => _p('Il massimo era $n in un giorno',
      'Previous best: $n in a day', 'El máximo era $n en un día',
      'Le maximum était $n en un jour');
  // --- impostazioni feedback ---
  String get feedbackSection =>
      _p('Feedback', 'Feedback', 'Respuesta', 'Retour');
  String get hapticsLabel =>
      _p('Vibrazione', 'Haptics', 'Vibración', 'Vibrations');
  String get hapticsSub => _p('Al tocco, ai traguardi e agli avvisi',
      'On taps, milestones and alerts', 'Al tocar, en metas y avisos',
      'Au toucher, aux étapes et aux alertes');
  String get progressAlertsLabel => _p('Avvisi sui progressi',
      'Progress alerts', 'Avisos de progreso', 'Alertes de progression');
  String get progressAlertsSub => _p('Ruggine, bonus e nuovi record',
      'Rust, bonus and new records', 'Óxido, bonus y nuevos récords',
      'Rouille, bonus et nouveaux records');
  // --- contatto ---
  String get contactSection =>
      _p('Contatti', 'Contact', 'Contacto', 'Contact');
  String get contactTitle =>
      _p('Scrivici', 'Write to us', 'Escríbenos', 'Écris-nous');
  String get contactSub => _p('Feedback, idee, problemi o domande',
      'Feedback, ideas, problems or questions',
      'Comentarios, ideas, problemas o preguntas',
      'Retours, idées, problèmes ou questions');
  String get contactSubject =>
      _p('Feedback su WAY', 'WAY feedback', 'Comentarios sobre WAY',
          'Retour sur WAY');
  String get contactCopy => _p('Copia indirizzo', 'Copy address',
      'Copiar dirección', "Copier l'adresse");
  String get contactCopied => _p('Indirizzo copiato', 'Address copied',
      'Dirección copiada', 'Adresse copiée');
  // --- statistiche anonime (PostHog, solo con consenso) ---
  String get privacySection =>
      _p('Privacy', 'Privacy', 'Privacidad', 'Confidentialité');
  String get analyticsLabel => _p("Statistiche d'uso anonime",
      'Anonymous usage stats', 'Estadísticas de uso anónimas',
      "Statistiques d'utilisation anonymes");
  String get analyticsSub => _p(
      'Quali funzioni usi, mai cosa scrivi',
      'Which features you use, never what you write',
      'Qué funciones usas, nunca lo que escribes',
      'Les fonctions que tu utilises, jamais ce que tu écris');
  String get obStatsKicker =>
      _p('Una domanda', 'One question', 'Una pregunta', 'Une question');
  String get obStatsTitle => _p('Ci dici cosa usi di WAY?',
      'Tell us what you use in WAY?', '¿Nos dices qué usas de WAY?',
      'Tu nous dis ce que tu utilises dans WAY ?');
  String get obStatsBody => _p(
      'Sapere quali funzioni usi ci dice cosa migliorare.',
      'Knowing which features you use tells us what to improve.',
      'Saber qué funciones usas nos dice qué mejorar.',
      'Savoir quelles fonctions tu utilises nous dit quoi améliorer.');
  String get statsSheetBody => _p(
      'Sapere quali funzioni usi ci dice cosa migliorare. Mai nomi di task, valori o chi sei.',
      'Knowing which features you use tells us what to improve. Never task names, values or who you are.',
      'Saber qué funciones usas nos dice qué mejorar. Nunca nombres de tareas, valores ni quién eres.',
      'Savoir quelles fonctions tu utilises nous dit quoi améliorer. Jamais de noms de tâches, de valeurs ni qui tu es.');
  String get obStatsYes =>
      _p('Sì, volentieri', 'Yes, sure', 'Sí, claro', 'Oui, volontiers');
  String get obStatsNo =>
      _p('No, grazie', 'No, thanks', 'No, gracias', 'Non merci');
  String get obStatsLater => _p('Puoi cambiare idea quando vuoi da Account.',
      'You can change your mind anytime in Account.',
      'Puedes cambiar de idea cuando quieras en Cuenta.',
      "Tu peux changer d'avis à tout moment dans Compte.");
  String get statsSentHead => _p('Inviato:', 'Sent:', 'Se envía:', 'Envoyé :');
  String get statsSentBody => _p(
      "quali funzioni e schermate apri, versione dell'app",
      'which features and screens you open, app version',
      'qué funciones y pantallas abres, versión de la app',
      "les fonctions et écrans que tu ouvres, version de l'app");
  String get statsNeverHead => _p('Mai:', 'Never:', 'Nunca:', 'Jamais :');
  String get statsNeverBody => _p(
      'nomi di task e obiettivi, i tuoi valori, chi sei',
      'task and goal names, your values, who you are',
      'nombres de tareas y objetivos, tus valores, quién eres',
      "noms de tâches et d'objectifs, tes valeurs, qui tu es");
  String get statsDetailsLink => _p('Cosa raccogliamo nel dettaglio',
      'What we collect, in detail', 'Qué recogemos, en detalle',
      'Ce que nous collectons, en détail');
  String get statsDetailsTitle => _p("Statistiche d'uso",
      'Usage statistics', 'Estadísticas de uso', "Statistiques d'utilisation");
  String get statsDetailsWhatHead =>
      _p('Cosa raccogliamo', 'What we collect', 'Qué recogemos', 'Ce que nous collectons');
  String get statsDetailsWhatBody => _p(
      "Quali funzioni e schermate usi (task creata o completata, level up, obiettivo creato, apertura dell'app), con dettagli tecnici come il tipo di task o un conteggio. Versione dell'app, sistema, modello del telefono, lingua e paese approssimativo. Un identificativo casuale creato sul telefono, non legato a te.",
      'Which features and screens you use (task created or completed, level up, goal created, app opened), with technical details such as the task type or a count. App version, system, phone model, language and approximate country. A random identifier made on your phone, not tied to you.',
      'Qué funciones y pantallas usas (tarea creada o completada, subida de nivel, objetivo creado, apertura de la app), con detalles técnicos como el tipo de tarea o un recuento. Versión de la app, sistema, modelo del teléfono, idioma y país aproximado. Un identificador aleatorio creado en el teléfono, no ligado a ti.',
      "Les fonctions et écrans que tu utilises (tâche créée ou terminée, montée de niveau, objectif créé, ouverture de l'app), avec des détails techniques comme le type de tâche ou un nombre. Version de l'app, système, modèle du téléphone, langue et pays approximatif. Un identifiant aléatoire créé sur le téléphone, non lié à toi.");
  String get statsDetailsNeverHead =>
      _p('Cosa mai', 'What never', 'Lo que nunca', 'Ce qui jamais');
  String get statsDetailsNeverBody => _p(
      "Nomi o contenuti di task, obiettivi e ambienti, i tuoi valori, il nome del profilo, la posizione precisa, registrazioni dello schermo.",
      'Names or contents of tasks, goals and places, your values, your profile name, your precise location, screen recordings.',
      'Nombres o contenidos de tareas, objetivos y ambientes, tus valores, el nombre del perfil, la ubicación precisa, grabaciones de pantalla.',
      "Noms ou contenus des tâches, objectifs et lieux, tes valeurs, le nom du profil, la position précise, des enregistrements d'écran.");
  String get statsDetailsWhoHead =>
      _p('Dove finiscono', 'Where it goes', 'A dónde van', 'Où elles vont');
  String get statsDetailsWhoBody => _p(
      'Su PostHog, nel suo cloud europeo (Francoforte), per al massimo 12 mesi.',
      "To PostHog, on its European cloud (Frankfurt), for at most 12 months.",
      'A PostHog, en su nube europea (Fráncfort), durante 12 meses como máximo.',
      'Chez PostHog, sur son cloud européen (Francfort), pendant 12 mois au maximum.');
  String get statsDetailsStopHead =>
      _p('Come smettere', 'How to stop', 'Cómo parar', 'Comment arrêter');
  String get statsDetailsStopBody => _p(
      "Dall'interruttore in Account, quando vuoi. Spegnendolo l'app smette di inviare e cancella l'identificativo dal telefono.",
      'With the switch in Account, whenever you like. Turning it off stops sending and deletes the identifier from your phone.',
      'Con el interruptor en Cuenta, cuando quieras. Al apagarlo la app deja de enviar y borra el identificador del teléfono.',
      "Avec l'interrupteur dans Compte, quand tu veux. En le coupant, l'app arrête d'envoyer et efface l'identifiant du téléphone.");
  String get statsDetailsPolicy => _p(
      'Informativa completa: way-app.it/privacy',
      'Full policy: way-app.it/privacy',
      'Política completa: way-app.it/privacy',
      'Politique complète : way-app.it/privacy');
  String get addTaskToEnv => _p('Aggiungi task', 'Add task', 'Añadir tarea',
      'Ajouter une tâche');
  String get noAddableTasks => _p('Nessuna task da aggiungere.',
      'No tasks to add.', 'No hay tareas para añadir.', 'Aucune tâche à ajouter.');
  String get editEnvironment => _p(
      'Modifica ambiente',
      'Edit place',
      'Editar entorno',
      'Modifier le lieu');
  String get noTasksCreated => _p(
      'Ancora nessuna task. Creane una in Abitudini.',
      'No tasks yet. Create one under Habits.',
      'Aún no hay tareas. Crea una en Hábitos.',
      'Aucune tâche pour l’instant. Crées-en une dans Habitudes.');

  // --- tasks screen ---
  String get tasksEyebrow => _p('Configurazione', 'Setup', 'Configuración',
      'Configuration');
  String get yourTasks =>
      _p('Le tue task', 'Your tasks', 'Tus tareas', 'Tes tâches');
  String get createNewTask => _p('Crea una nuova task', 'Create a new task',
      'Crear una nueva tarea', 'Créer une nouvelle tâche');
  String get nothingYet =>
      _p('Ancora niente', 'Nothing yet', 'Todavía nada', 'Rien pour l’instant');
  String get noTasksBody => _p(
      'Una task è qualcosa che vuoi fare con costanza. Creane una per iniziare.',
      'A task is something you want to do consistently. Create one to start.',
      'Una tarea es algo que quieres hacer con constancia. Crea una para empezar.',
      'Une tâche, c’est quelque chose que tu veux faire régulièrement. Crées-en une pour commencer.');
  String get myCoreSession => 'My Core Session';
  String nTasks(int n) =>
      _p('$n task', '$n task${n == 1 ? '' : 's'}', '$n tarea${n == 1 ? '' : 's'}',
          '$n tâche${n == 1 ? '' : 's'}');
  String get coreLockedDesc => _p(
      'Le task sempre attive, in ogni ambiente. Si sblocca con la prima task.',
      'Tasks that are always on, in every place. Unlocks with your first task.',
      'Las tareas siempre activas, en todos los entornos. Se desbloquea con tu primera tarea.',
      'Les tâches toujours actives, dans tous les lieux. Se débloque avec ta première tâche.');
  String get dropToRemoveCore => _p(
      '↑ RILASCIA QUI PER TOGLIERE DAL NUCLEO',
      '↑ DROP HERE TO REMOVE FROM THE CORE',
      '↑ SUELTA AQUÍ PARA QUITAR DEL NÚCLEO',
      '↑ DÉPOSE ICI POUR RETIRER DU NOYAU');
  String get addShort => _p('Aggiungi', 'Add', 'Añadir', 'Ajouter');

  // --- varianti delle task ---
  String variantCount(int n) =>
      _p('$n varianti', '$n variants', '$n variantes', '$n variantes');
  /// Accanto all'ambiente attivo, nell'elenco delle varianti.
  String get hereShort => _p('qui', 'here', 'aquí', 'ici');
  String variantHint(String name, int n) => _p(
      'Hai $n task «$name»: vuoi unirle come varianti della stessa abitudine?',
      'You have $n “$name” tasks: merge them as variants of one habit?',
      'Tienes $n tareas «$name»: ¿las unes como variantes del mismo hábito?',
      'Tu as $n tâches « $name » : les regrouper en variantes d’une même habitude ?');
  String get variantMerge => _p('Unisci come varianti', 'Merge as variants',
      'Unir como variantes', 'Regrouper en variantes');
  String get variantKeepApart => _p('Tienile separate', 'Keep them apart',
      'Mantenerlas separadas', 'Les garder séparées');
  String get variantsMerged => _p('Varianti unite', 'Variants merged',
      'Variantes unidas', 'Variantes regroupées');
  String notInPlace(String name, String place) => _p(
      '"$name" non è in $place', '"$name" isn\'t in $place',
      '"$name" no está en $place', '« $name » n\'est pas dans $place');
  String get notInPlaceBody => _p(
      'Aggiungila così com’è, o crea una variante con orario, nome e livello propri.',
      'Add it as it is, or create a variant with its own time, name and level.',
      'Añádela tal cual o crea una variante con su propio horario, nombre y nivel.',
      'Ajoute-la telle quelle, ou crée une variante avec son horaire, son nom et son niveau.');
  String addToPlace(String place) => _p('Aggiungi a $place', 'Add to $place',
      'Añadir a $place', 'Ajouter à $place');
  /// " (LV2)" dopo il nome; niente per chi non ha un livello (astinenza).
  static String _lv(int? level) => level == null ? '' : ' (LV$level)';

  String addVariantToPlace(String name, int? level, String place) => _p(
      'Aggiungi "$name"${_lv(level)} a $place',
      'Add "$name"${_lv(level)} to $place',
      'Añadir "$name"${_lv(level)} a $place',
      'Ajouter « $name »${_lv(level)} à $place');
  String createVariantFor(String place) => _p('Crea una variante per $place',
      'Create a variant for $place', 'Crear una variante para $place',
      'Créer une variante pour $place');
  String get variantCreated => _p(
      'Variante creata: orario e requisiti si possono sistemare per 12 ore',
      'Variant created: time and requirements can be adjusted for 12 hours',
      'Variante creada: horario y requisitos se pueden ajustar durante 12 horas',
      'Variante créée : horaire et exigences modifiables pendant 12 heures');
  String addedToPlace(String name, String place) => _p('$name ora è in $place',
      '$name is now in $place', '$name ahora está en $place',
      '$name est maintenant dans $place');
  String get linkAsVariant => _p('Collega come variante di…',
      'Link as a variant of…', 'Vincular como variante de…',
      'Lier comme variante de…');
  String get linkAsVariantTitle => _p('Variante di quale task?',
      'A variant of which task?', '¿Variante de qué tarea?',
      'Variante de quelle tâche ?');
  String get linkAsVariantBody => _p(
      'Ognuna tiene livello e storico. Nella lista compaiono insieme.',
      'Each keeps its own level and history. They show together in the list.',
      'Cada una conserva su nivel e historial. En la lista aparecen juntas.',
      'Chacune garde son niveau et son historique. Elles apparaissent ensemble dans la liste.');
  String get noVariantTargets => _p('Nessun\'altra task da collegare',
      'No other task to link', 'Ninguna otra tarea para vincular',
      'Aucune autre tâche à lier');
  String get unlinkVariant => _p('Separa dalle varianti',
      'Detach from variants', 'Separar de las variantes',
      'Détacher des variantes');
  String get variantLinked => _p('Collegata come variante',
      'Linked as a variant', 'Vinculada como variante', 'Liée comme variante');
  /// Dopo un collegamento che lascia piu' varianti nello stesso posto.
  String get variantLinkedOverlap => _p(
      'Varianti collegate: dove ce n\'è più di una ne vale una sola',
      'Variants linked: where there is more than one, only one counts',
      'Variantes vinculadas: donde hay más de una, solo cuenta una',
      'Variantes liées : là où il y en a plusieurs, une seule compte');
  String variantReplaced(String name, int? level, String old, int? oldLevel) => _p(
      '"$name"${_lv(level)} prende il posto di "$old"${_lv(oldLevel)}',
      '"$name"${_lv(level)} takes the place of "$old"${_lv(oldLevel)}',
      '"$name"${_lv(level)} ocupa el lugar de "$old"${_lv(oldLevel)}',
      '« $name »${_lv(level)} remplace « $old »${_lv(oldLevel)}');
  String variantCovered(String name, int? level) => _p(
      'In pausa: qui vale "$name"${_lv(level)}',
      'Paused: "$name"${_lv(level)} counts here',
      'En pausa: aquí cuenta "$name"${_lv(level)}',
      'En pause : ici compte « $name »${_lv(level)}');
  String variantCoveredIn(String name, int? level, String place) => _p(
      'In pausa: in $place vale "$name"${_lv(level)}',
      'Paused: "$name"${_lv(level)} counts in $place',
      'En pausa: en $place cuenta "$name"${_lv(level)}',
      'En pause : dans $place compte « $name »${_lv(level)}');
  String variantDoneToday(String name, int? level) => _p(
      'Già fatta oggi con "$name"${_lv(level)}',
      'Already done today with "$name"${_lv(level)}',
      'Ya hecha hoy con "$name"${_lv(level)}',
      'Déjà faite aujourd\'hui avec « $name »${_lv(level)}');
  String variantCoversCore(String name, int? level) => _p(
      'Al posto di "$name"${_lv(level)} della Core Session',
      'Instead of "$name"${_lv(level)} from the Core Session',
      'En lugar de "$name"${_lv(level)} de la Core Session',
      'À la place de « $name »${_lv(level)} de la Core Session');
  String get variantUnlinked => _p('Ora è una task a sé',
      'Now a task of its own', 'Ahora es una tarea independiente',
      'C\'est maintenant une tâche à part');
  String get noPlaceShort => _p(
      'nessun ambiente',
      'no place',
      'ningún entorno',
      'aucun lieu');

  // --- sheets (dettaglio task / elimina / criterio / place) ---
  String get inCore => _p(
      'nel Core',
      'in the Core',
      'en el Core',
      'dans le Core');
  String get outOfCore => _p(
      'fuori dal Core',
      'not in the Core',
      'fuera del Core',
      'hors du Core');
  String get openDetails => _p('Apri dettagli', 'Open details',
      'Abrir detalles', 'Ouvrir les détails');
  String get removeFromCore => _p(
      'Togli dal Core',
      'Remove from Core',
      'Quitar del Core',
      'Retirer du Core');
  String get addToCore => _p(
      'Aggiungi al Core',
      'Add to Core',
      'Añadir al Core',
      'Ajouter au Core');
  String get deleteTask =>
      _p('Elimina task', 'Delete task', 'Eliminar tarea', 'Supprimer la tâche');
  String deleteConfirm(String name) => _p('Eliminare "$name"?', 'Delete "$name"?',
      '¿Eliminar "$name"?', 'Supprimer "$name" ?');
  String get deleteBodyCore => _p(
      'La perdi ovunque, con criteri e storico. Non si può annullare.',
      'It goes everywhere, along with its criteria and history. This can’t be undone.',
      'La pierdes en todas partes, con criterios e historial. No se puede deshacer.',
      'Tu la perds partout, avec ses critères et son historique. C’est irréversible.');
  String get deleteBodyPlain => _p(
      'Perdi anche criteri e storico. Non si può annullare.',
      'You also lose its criteria and history. This can’t be undone.',
      'También pierdes criterios e historial. No se puede deshacer.',
      'Tu perds aussi ses critères et son historique. C’est irréversible.');
  String get delete => _p('Elimina', 'Delete', 'Eliminar', 'Supprimer');
  String get taskDeleted => _p('Task eliminata', 'Task deleted',
      'Tarea eliminada', 'Tâche supprimée');
  String objective(String target) => _p('Obiettivo $target', 'Target $target',
      'Objetivo $target', 'Objectif $target');
  String get noCriterion =>
      _p('Nessun criterio.', 'No criteria.', 'Sin criterios.', 'Aucun critère.');
  String get coreNote => _p(
      'Valgono in ogni ambiente con il Core attivo.',
      'They count in every place with the Core on.',
      'Valen en todos los entornos con el Core activo.',
      'Elles comptent dans tous les lieux où le Core est actif.');
  String get allInCore => _p(
      'Tutte le task sono già nel Core.',
      'All tasks are already in the Core.',
      'Todas las tareas ya están en el Core.',
      'Toutes les tâches sont déjà dans le Core.');
  String get newCriterion => _p('Nuovo criterio', 'New criterion',
      'Nuevo criterio', 'Nouveau critère');
  String get editCriterion => _p('Modifica criterio', 'Edit criterion',
      'Editar criterio', 'Modifier le critère');
  String get criterionHelp => _p(
      'Se non lo rispetti, la giornata non conta.',
      'If you don’t meet it, the day doesn’t count.',
      'Si no lo cumples, el día no cuenta.',
      'Si tu ne le respectes pas, la journée ne compte pas.');
  String get noTasks => _p('Nessuna task.', 'No tasks.', 'Sin tareas.', 'Aucune tâche.');
  String get edit => _p('Modifica', 'Edit', 'Editar', 'Modifier');
  String get activate => _p('Attiva', 'Activate', 'Activar', 'Activer');
  String get deleteEnvironment => _p(
      'Elimina ambiente',
      'Delete place',
      'Eliminar entorno',
      'Supprimer le lieu');
  String get environmentDeleted => _p(
      'Ambiente eliminato',
      'Place deleted',
      'Entorno eliminado',
      'Lieu supprimé');

  // --- nuovo onboarding (welcome flow) ---
  String get obWelcomeKicker =>
      _p('Benvenuto', 'Welcome', 'Bienvenido', 'Bienvenue');
  String get obWelcomeTitle => _p(
      'Non la solita lista.',
      'Not just another checklist.',
      'No es otra lista más.',
      'Pas une liste de plus.');
  String get obWelcomeBody => _p(
      'Le tue abitudini lavorano insieme e crescono con te.',
      'Your habits work together and grow with you.',
      'Tus hábitos se ayudan entre sí y crecen contigo.',
      'Tes habitudes s’entraident et grandissent avec toi.');
  String get obStart => _p('Inizia', 'Start', 'Empezar', 'Commencer');
  String get obPickTitle => _p('Cosa vuoi costruire per primo?',
      'What do you want to build first?', '¿Qué quieres construir primero?',
      'Que veux-tu construire en premier ?');
  String get obPickBody => _p(
      'Parti da un sistema pronto o crea la tua prima task.',
      'Start with a ready-made system or create your first task.',
      'Empieza con un sistema listo o crea tu primera tarea.',
      'Pars d’un système tout prêt ou crée ta première tâche.');
  String get obPickOwn => _p('Parto da zero', 'Start from scratch',
      'Empiezo de cero', 'Je pars de zéro');
  String get obPickOwnSub => _p(
      'Crei la prima task, un passo alla volta',
      'Create your first task, step by step',
      'Creas tu primera tarea, paso a paso',
      'Tu crées ta première tâche, pas à pas');
  String get obOwnKicker => _p('La tua prima task', 'Your first task',
      'Tu primera tarea', 'Ta première tâche');
  String get obOwnTitle => _p(
      'Comincia in piccolo.',
      'Start small.',
      'Empieza por algo pequeño.',
      'Commence petit.');
  String get obOwnBody => _p(
      'Scegli qualcosa da fare con costanza, come leggere 10 minuti.',
      'Pick something to do consistently, like reading for 10 minutes.',
      'Elige algo que hacer con constancia, como leer 10 minutos.',
      'Choisis quelque chose à faire régulièrement, comme lire 10 minutes.');
  String get obOwnCreate => _p('Crea la prima task', 'Create your first task',
      'Crear la primera tarea', 'Créer ma première tâche');
  String get obOwnLater => _p('Lo faccio dopo', 'I’ll do it later',
      'Lo haré luego', 'Plus tard');
  String get obPlacesKicker => _p(
      'Core e ambienti',
      'Core and places',
      'Core y entornos',
      'Core et lieux');
  String get obPlacesTitle => _p('Ogni task ha il suo posto.',
      'Every task has its place.', 'Cada tarea tiene su lugar.',
      'Chaque tâche a sa place.');
  String get obPlacesBody => _p(
      'Le task nel Core valgono sempre. Per casa, ufficio o vacanza crea un ambiente in Abitudini e attivalo quando serve.',
      'Core tasks always count. For home, office or holidays, create a place under Habits and turn it on when you need it.',
      'Las tareas del Core valen siempre. Para casa, oficina o vacaciones, crea un entorno en Hábitos y actívalo cuando toque.',
      'Les tâches du Core comptent toujours. Pour la maison, le bureau ou les vacances, crée un lieu dans Habitudes et active-le au besoin.');
  String get obPlacesOk => _p('Ho capito', 'Got it', 'Entendido', 'Compris');
  String get obBack => _p('Indietro', 'Back', 'Atrás', 'Retour');
  // Consigli del wizard quando si crea la prima task.
  String get firstTaskName => _p(
      'Sii preciso: «Leggere 10 minuti» è meglio di «Leggere di più».',
      'Be specific: “Read for 10 minutes” beats “Read more”.',
      'Sé concreto: «Leer 10 minutos» es mejor que «Leer más».',
      'Sois précis : « Lire 10 minutes » vaut mieux que « Lire plus ».');
  String get firstTaskKind => _p(
      'In dubbio lascia la prima: basta segnarla come fatta.',
      'Not sure? Keep the first one: just mark it done.',
      'Si dudas, deja la primera: solo la marcas como hecha.',
      'Dans le doute, garde la première : il suffit de la cocher.');
  String get firstTaskDays => _p(
      'Sono già attivi tutti: spegni quelli che non vuoi.',
      'They’re all on already: turn off the ones you don’t want.',
      'Ya están todos activos: quita los que no quieras.',
      'Ils sont tous activés : désactive ceux que tu ne veux pas.');
  String get firstTaskCriteria => _p(
      'Per la prima task puoi saltarlo.',
      'You can skip this for your first task.',
      'En la primera tarea puedes saltártelo.',
      'Tu peux passer cette étape pour la première tâche.');
  String get firstTaskPlace => _p(
      'Abbiamo scelto il Core: sarà attiva da subito.',
      'We picked the Core: it’ll be active right away.',
      'Hemos elegido el Core: estará activa enseguida.',
      'On a choisi le Core : elle sera active tout de suite.');
  String get obPickStarter =>
      _p('Parti leggero', 'Start light', 'Empieza ligero', 'Commence léger');
  String get obPickStarterSub => _p('Micro-abitudini facilissime',
      'Super-easy micro-habits', 'Microhábitos muy fáciles', 'Micro-habitudes très faciles');
  String get obPickSleep =>
      _p('Dormire meglio', 'Sleep better', 'Dormir mejor', 'Mieux dormir');
  String get obPickMorning =>
      _p('La mattina', 'The morning', 'La mañana', 'Le matin');
  String get obPickTraining =>
      _p('Allenarmi', 'Train', 'Entrenar', "M'entraîner");
  String get obPickFocus =>
      _p('Concentrarmi', 'Focus', 'Concentrarme', 'Me concentrer');
  String obActivatePack(String name) => _p('Attiva "$name"', 'Activate "$name"',
      'Activar "$name"', 'Activer « $name »');
  String get obChooseAnother =>
      _p('Scegli un altro', 'Choose another', 'Elegir otro', 'En choisir un autre');
  String get obNotifyKicker =>
      _p('Promemoria', 'Reminders', 'Recordatorios', 'Rappels');
  String get obNotifyTitle => _p('Te lo ricordiamo noi.',
      "We'll remind you.", 'Te lo recordamos.', 'On te le rappelle.');
  String get obNotifyBody => _p(
      'Un avviso al momento giusto, niente spam.',
      'A nudge at the right time, no spam.',
      'Un aviso en el momento justo, sin spam.',
      'Un rappel au bon moment, pas de spam.');
  String get obNotifyYes => _p('Attiva i promemoria', 'Turn on reminders',
      'Activar recordatorios', 'Activer les rappels');
  String get obNotNow =>
      _p('Non ora', 'Not now', 'Ahora no', 'Pas maintenant');
  String get obPromiseKicker =>
      _p('Ci sei', "You're set", 'Ya está', 'C’est prêt');
  String get obPromiseTitle => _p(
      'Tutto pronto.',
      'All set.',
      'Todo listo.',
      'Tout est prêt.');
  String get obPromiseBody => _p(
      'Per oggi basta completare la prima task.',
      'For today, just complete your first task.',
      'Por hoy basta con completar la primera tarea.',
      'Pour aujourd’hui, fais juste ta première tâche.');
  String get obPromiseEmptyTitle => _p('WAY è pronta per te.',
      'WAY is ready for you.', 'WAY está lista para ti.', 'WAY est prête pour toi.');
  String get obPromiseEmptyBody => _p(
      'Crea la prima task in Abitudini quando vuoi.',
      'Create your first task under Habits whenever you like.',
      'Crea tu primera tarea en Hábitos cuando quieras.',
      'Crée ta première tâche dans Habitudes quand tu veux.');
  String get obGo => _p('Entra in WAY', 'Enter WAY', 'Entrar en WAY', 'Entrer dans WAY');

  // --- onboarding flow & nav ---
  String get navToday => _p('Oggi', 'Today', 'Hoy', 'Aujourd’hui');
  String get navHabits => _p('Abitudini', 'Habits', 'Hábitos', 'Habitudes');
  String get navGoals => _p('Obiettivi', 'Goals', 'Objetivos', 'Objectifs');
  String get navTrend => _p('Andamento', 'Progress', 'Progreso', 'Progrès');
  String get habitsTasks => _p('Task', 'Tasks', 'Tareas', 'Tâches');
  String get habitsPlaces => _p('Ambienti', 'Places', 'Entornos', 'Lieux');

  String get signLabel => _p('SEGNO', 'SIGN', 'SIGNO', 'SIGNE');
  String get turnOnEnvBelow => _p(
      'ATTIVA UN AMBIENTE QUI SOTTO',
      'TURN ON A PLACE BELOW',
      'ACTIVA UN ENTORNO AQUÍ ABAJO',
      'ACTIVE UN LIEU CI-DESSOUS');
  String get activeEnvCaps => _p(
      'AMBIENTE ATTIVO',
      'ACTIVE PLACE',
      'ENTORNO ACTIVO',
      'LIEU ACTIF');

  String get removeFromEnv => _p(
      'Togli dall’ambiente',
      'Remove from this place',
      'Quitar del entorno',
      'Retirer de ce lieu');
  String get editTask =>
      _p('Modifica task', 'Edit task', 'Editar tarea', 'Modifier la tâche');
  String get renameTask => _p('Rinomina task', 'Rename task',
      'Renombrar tarea', 'Renommer la tâche');
  String get editExpired => _p('Il tempo per le modifiche è scaduto',
      'The time for changes is over', 'El tiempo para los cambios ha terminado',
      'Le délai de modification est écoulé');
  String get fromTomorrowCaps => _p('DA DOMANI', 'FROM TOMORROW',
      'DESDE MAÑANA', 'DÈS DEMAIN');
  String get pickOneDay => _p('Scegli almeno un giorno', 'Pick at least one day',
      'Elige al menos un día', 'Choisis au moins un jour');

  String get growthCurve => _p('CURVA DI CRESCITA', 'GROWTH CURVE',
      'CURVA DE CRECIMIENTO', 'COURBE DE CROISSANCE');

  String get reactivateTask => _p('Riabilita task', 'Reactivate task',
      'Reactivar tarea', 'Réactiver la tâche');
  String get taskReactivated => _p('Task riabilitata', 'Task reactivated',
      'Tarea reactivada', 'Tâche réactivée');

  String get whenLabel => _p('QUANDO', 'WHEN', 'CUÁNDO', 'QUAND');

  String get convert => _p('Converti', 'Convert', 'Convertir', 'Convertir');

  // --- date (nomi localizzati, gia' capitalizzati) ---
  List<String> get months {
    switch (lang) {
      case AppLang.en:
        return const [
          'January', 'February', 'March', 'April', 'May', 'June', 'July',
          'August', 'September', 'October', 'November', 'December'
        ];
      case AppLang.es:
        return const [
          'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio',
          'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'
        ];
      case AppLang.fr:
        return const [
          'Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet',
          'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'
        ];
      case AppLang.it:
        return const [
          'Gennaio', 'Febbraio', 'Marzo', 'Aprile', 'Maggio', 'Giugno',
          'Luglio', 'Agosto', 'Settembre', 'Ottobre', 'Novembre', 'Dicembre'
        ];
    }
  }

  List<String> get daysLong {
    switch (lang) {
      case AppLang.en:
        return const [
          'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday',
          'Sunday'
        ];
      case AppLang.es:
        return const [
          'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado',
          'Domingo'
        ];
      case AppLang.fr:
        return const [
          'Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi',
          'Dimanche'
        ];
      case AppLang.it:
        return const [
          'Lunedì', 'Martedì', 'Mercoledì', 'Giovedì', 'Venerdì', 'Sabato',
          'Domenica'
        ];
    }
  }

  List<String> get daysShort {
    switch (lang) {
      case AppLang.en:
        return const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      case AppLang.es:
        return const ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
      case AppLang.fr:
        return const ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'];
      case AppLang.it:
        return const ['Lun', 'Mar', 'Mer', 'Gio', 'Ven', 'Sab', 'Dom'];
    }
  }
}

/// Rende disponibile [S] in tutto l'albero. Posizionato sopra MaterialApp,
/// cosi' lo vedono anche le route e i dialog.
class L10nScope extends InheritedWidget {
  const L10nScope({super.key, required this.strings, required super.child});

  final S strings;

  static S of(BuildContext context) {
    final w = context.dependOnInheritedWidgetOfExactType<L10nScope>();
    return w?.strings ?? const S(AppLang.it);
  }

  @override
  bool updateShouldNotify(L10nScope old) => old.strings.lang != strings.lang;
}

extension L10nX on BuildContext {
  /// Stringhe localizzate correnti.
  S get s => L10nScope.of(this);
}
