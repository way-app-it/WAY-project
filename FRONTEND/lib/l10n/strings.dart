import 'package:flutter/widgets.dart';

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
  String get timingLinked =>
      _p('Codipendente', 'Linked', 'Vinculada', 'Liée');
  String get windowFree => _p('Libera', 'Open', 'Libre', 'Libre');
  String get editorLevelUp => 'LEVEL UP';
  String targetNow(String v) => _p('Ora $v: alzalo se ti viene facile',
      'Now $v: raise it if it feels easy', 'Ahora $v: súbelo si te resulta fácil',
      'Actuel $v : augmente-le si c’est facile');
  String targetFromTo(String a, String b) =>
      _p('Da $a a $b', 'From $a to $b', 'De $a a $b', 'De $a à $b');
  String get upgradeToNumber => _p('Misura una quantità (diventa number)',
      'Track a quantity (make it a number)', 'Mide una cantidad (pasa a número)',
      'Mesurer une quantité (devient nombre)');
  String get keepAsCheck => _p('Lasciala a spunta', 'Keep it as a check',
      'Déjala como casilla', 'La garder en case à cocher');
  String get companionCaps => _p('NUOVA TASK NELL’AMBIENTE',
      'NEW TASK IN THE ENVIRONMENT', 'NUEVA TAREA EN EL ENTORNO',
      'NOUVELLE TÂCHE DANS L’ENVIRONNEMENT');
  String get companionCapsCore =>
      _p('NUOVA TASK NEL CORE', 'NEW TASK IN THE CORE', 'NUEVA TAREA EN EL CORE',
          'NOUVELLE TÂCHE DANS LE CORE');
  String get companionAdd => _p('+ aggiungi una task all’ambiente',
      '+ add a task to the environment', '+ añadir una tarea al entorno',
      '+ ajouter une tâche à l’environnement');
  String get companionAddCore => _p('+ aggiungi una task al Core',
      '+ add a task to the Core', '+ añadir una tarea al Core',
      '+ ajouter une tâche au Core');
  String get companionNameHint => _p('es. Stretching dopo la corsa',
      'e.g. Stretching after the run', 'p. ej. Estiramientos tras correr',
      'ex. Étirements après la course');
  String companionNote(String main, bool core) => core
      ? _p(
          'Vive per conto suo. Se $main scende di livello esce dal Core; per i prossimi level up di $main deve restare in salute.',
          'It lives on its own. If $main levels down it leaves the Core; $main can level up again only while it stays healthy.',
          'Va por su cuenta. Si $main baja de nivel sale del Core; $main solo sube de nivel si esta sigue sana.',
          'Elle vit seule. Si $main perd un niveau, elle quitte le Core ; $main ne monte que si elle reste en bonne santé.')
      : _p(
          'Vive per conto suo. Se $main scende di livello esce dall’ambiente; per i prossimi level up di $main deve restare in salute.',
          'It lives on its own. If $main levels down it leaves the environment; $main can level up again only while it stays healthy.',
          'Va por su cuenta. Si $main baja de nivel sale del entorno; $main solo sube de nivel si esta sigue sana.',
          'Elle vit seule. Si $main perd un niveau, elle quitte l’environnement ; $main ne monte que si elle reste en bonne santé.');
  String upgradeWaitsFor(String name, int pct) => _p(
      'Level up in attesa: $name è al $pct% di salute (serve 80%)',
      'Level up on hold: $name is at $pct% health (needs 80%)',
      'Subida en espera: $name está al $pct% de salud (necesita 80%)',
      'Montée en attente : $name est à $pct % de santé (80 % requis)');
  String get editorReconfig =>
      _p('RICONFIGURA', 'RECONFIGURE', 'RECONFIGURAR', 'RECONFIGURER');
  String get editorEdit => _p('MODIFICA', 'EDIT', 'EDITAR', 'MODIFIER');
  String get hoursCaps => _p('ORARIO', 'TIME', 'HORARIO', 'HORAIRE');
  String get healthCaps => _p('SALUTE', 'HEALTH', 'SALUD', 'SANTÉ');
  String get targetCaps => 'TARGET';
  String get presentInCaps =>
      _p('PRESENTE IN', 'USED IN', 'PRESENTE EN', 'PRÉSENTE DANS');
  String criteriaCaps(int n) => _p('CRITERI DI VALIDAZIONE ($n)',
      'VALIDATION CRITERIA ($n)', 'CRITERIOS DE VALIDACIÓN ($n)',
      'CRITÈRES DE VALIDATION ($n)');
  String criteriaCount(int n) =>
      _p('$n criteri', '$n criteria', '$n criterios', '$n critères');
  String get newestFirst =>
      _p('↓ RECENTI', '↓ NEWEST', '↓ RECIENTES', '↓ RÉCENTS');
  String get oldestFirst => _p('↑ MENO RECENTI', '↑ OLDEST',
      '↑ MÁS ANTIGUOS', '↑ PLUS ANCIENS');
  String rustingNote(int health, int left) => _p(
      'Arrugginita · salute $health% · ~$left completamenti di fila per togliere la ruggine. Oppure ridimensionala o archiviala.',
      'Rusty · health $health% · ~$left completions in a row to remove the rust. Or scale it down or archive it.',
      'Se está oxidando · $health% de salud · ~$left completados seguidos para limpiarla. O redúcela o archívala.',
      'Elle rouille · $health% de santé · ~$left réussites régulières pour la nettoyer. Ou allège-la ou archive-la.');
  String outOfCoreToast(String name) => _p('$name fuori dal nucleo',
      '$name out of the core', '$name fuera del núcleo', '$name hors du noyau');
  String inCoreToast(String name) => _p("$name è nel nucleo",
      '$name is in the core', '$name está en el núcleo', '$name est dans le noyau');
  String get criterionExample => _p(
      'Es. blocchi da almeno 45 minuti continuativi',
      'E.g. blocks of at least 45 uninterrupted minutes',
      'P. ej. bloques de al menos 45 minutos seguidos',
      'Ex. des blocs d’au moins 45 minutes sans pause');
  String healthPct(int h) =>
      _p('Salute $h%', 'Health $h%', 'Salud $h%', 'Santé $h%');
  String get healthFine => _p(
      'Nessuna ruggine: il bonus costanza resta pieno.',
      'No rust: your consistency bonus stays full.',
      'En forma. Sigue así: el bono de constancia sigue completo.',
      'En forme. Continue : le bonus de constance reste plein.');
  String healthRusty(String weight, int left) => _p(
      'Arrugginita: oggi vale ×$weight (saltarla costa di più, farla rende di più) e mette in pausa parte del bonus costanza. Per togliere la ruggine: ~$left ${left == 1 ? 'completamento' : 'completamenti'} di fila.',
      'Rusty: today it is worth ×$weight (skipping costs more, doing it pays more) and it pauses part of your consistency bonus. To remove the rust: ~$left ${left == 1 ? 'completion' : 'completions'} in a row.',
      'Descuidada: hoy vale ×$weight (saltarla cuesta más, hacerla rinde más) y pausa parte del bono de constancia. Hace falta constancia para limpiarla: ~$left ${left == 1 ? 'completado' : 'completados'} seguidos.',
      'Négligée : aujourd’hui elle vaut ×$weight (la sauter coûte plus, la faire rapporte plus) et met en pause une partie du bonus de constance. Il faut de la constance pour la nettoyer : ~$left ${left == 1 ? 'réussite' : 'réussites'} d’affilée.');
  /// Soglia della review, nella spia della salute (sotto soglia o no).
  String reviewAt(int health) => _p(
      'Se la salute scende al $health% puoi rivederla: la rendi più facile o scendi di livello, e la ruggine si azzera.',
      'If health drops to $health% you can review it: make it easier or level down, and the rust is cleared.',
      'Si la salud baja al $health% puedes revisarla: la haces más fácil o bajas de nivel, y el óxido se borra.',
      'Si la santé tombe à $health %, tu peux la revoir : rends-la plus facile ou descends d’un niveau, et la rouille disparaît.');
  String reviewOpen(int health) => _p(
      'La salute è scesa al $health% o meno: tocca Rivedi sulla card per renderla più facile o scendere di livello. La ruggine si azzera.',
      'Health is at $health% or below: tap Review on the card to make it easier or level down. The rust is cleared.',
      'La salud está al $health% o menos: toca Revisar en la tarjeta para hacerla más fácil o bajar de nivel. El óxido se borra.',
      'La santé est à $health % ou moins : touche Revoir sur la carte pour la rendre plus facile ou descendre d’un niveau. La rouille disparaît.');
  String get reviewCleansRust => _p(
      'Quando confermi, la ruggine si azzera e la task riparte pulita.',
      'When you confirm, the rust is cleared and the task starts fresh.',
      'Al confirmar, el óxido se borra y la tarea empieza de cero.',
      'Quand tu confirmes, la rouille disparaît et la tâche repart à neuf.');
  String get yourEnvironments => _p('I tuoi ambienti', 'Your places',
      'Tus entornos', 'Tes lieux');
  String get envExplain => _p(
      'Un ambiente è un carico di lavoro che ha senso in un posto e in un periodo. Senza ambienti resta attiva solo la core session.',
      'A place is a workload that makes sense in a location and a period. Without places only the core session stays active.',
      'Un entorno es una carga de trabajo que tiene sentido en un lugar y un periodo. Sin entornos solo queda activa la core session.',
      'Un lieu est une charge de travail qui a du sens à un endroit et à une période. Sans lieux, seule la core session reste active.');
  String get hubEmpty => _p('Hub vuoto', 'Empty hub', 'Hub vacío', 'Hub vide');
  String tasksLoaded(int n) => _p('$n task in carico', '$n tasks loaded',
      '$n tareas cargadas', '$n tâches chargées');
  String get frequencyCaps =>
      _p('TIPOLOGIA', 'FREQUENCY', 'FRECUENCIA', 'FRÉQUENCE');
  String get periodDaily =>
      _p('Giornaliera', 'Daily', 'Diaria', 'Quotidienne');
  String get periodWeekly =>
      _p('Settimanale', 'Weekly', 'Semanal', 'Hebdomadaire');
  String get periodDailyNote => _p('Va fatta in ogni giorno selezionato.',
      'Do it on every selected day.', 'Hazla cada día seleccionado.',
      'À faire chaque jour sélectionné.');
  String get periodWeeklyNote => _p(
      'Basta farla una volta, in uno dei giorni selezionati.',
      'Once is enough, on any of the selected days.',
      'Basta una vez, en uno de los días seleccionados.',
      'Une fois suffit, l’un des jours sélectionnés.');
  String get fromHour => _p('Dalle', 'From', 'Desde', 'De');
  String get toHour => _p('Alle', 'To', 'Hasta', 'À');
  String get allDay =>
      _p('Tutto il giorno', 'All day', 'Todo el día', 'Toute la journée');
  String windowLengthNote(String len) => _p('Finestra di $len',
      '$len window', 'Ventana de $len', 'Fenêtre de $len');
  String get timeStepNote => _p('Passi di 5 minuti', '5-minute steps',
      'Pasos de 5 minutos', 'Pas de 5 minutes');
  String get timeAdjustedNote => _p(
      'Fuori dalla finestra possibile: usiamo l’orario più vicino',
      'Outside the allowed window: the closest time is used',
      'Fuera de la ventana posible: se usa la hora más cercana',
      'Hors de la plage possible : l’heure la plus proche est utilisée');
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
  String get rewardAllClosed => _p('tutte le task chiuse', 'every task closed',
      'todas las tareas cerradas', 'toutes les tâches bouclées');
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
  String get levelUpSuggestedHint => _p('Consigliato: la task è diventata facile',
      'Suggested: the task has become easy', 'Sugerido: la tarea se volvió fácil',
      'Conseillé : la tâche est devenue facile');

  String get refreshToday => _p('Aggiorna Oggi', 'Refresh Today',
      'Actualizar Hoy', 'Actualiser Aujourd’hui');
  String get todayRefreshed =>
      _p('Aggiornato', 'Updated', 'Actualizado', 'Actualisé');

  String upgradeIn(int level, int left) => _p(
      'LV$level tra $left ${left == 1 ? 'riuscita' : 'riuscite'}',
      'LV$level in $left ${left == 1 ? 'success' : 'successes'}',
      'LV$level en $left ${left == 1 ? 'logro' : 'logros'}',
      'LV$level dans $left ${left == 1 ? 'réussite' : 'réussites'}');

  String coreCardSub(int n) => _p(
      '$n task · attive in ogni ambiente che la tiene accesa',
      '$n tasks · active in every place that keeps it on',
      '$n tareas · activas en cada entorno que la mantiene',
      '$n tâches · actives dans chaque lieu qui la garde');

  String get tasksInCore => _p('Task nella Core Session',
      'Tasks in the Core Session', 'Tareas de la Core Session',
      'Tâches de la Core Session');

  String get info => _p('Info', 'Info', 'Info', 'Info');
  String get bonusRustInfo => _p(
      'Il bonus nasce dalle serie (da 3 giorni di fila) e da quello che le number fanno oltre il target. Sale in modo lineare: veloce fino al 30%, poi a metà velocità fino al tetto del +60%. Una task da sola arriva al massimo al +30%.\n\n'
          'La ruggine lo mette in pausa: cresce quando salti una task e conta come somma, quindi una o due task trascurate bastano a fermarne gran parte. Se hai costanza oltre il tetto, quel margine ne assorbe un po\'.\n\n'
          'Per toglierla completa la task più volte di fila. Superare il target o farla subito dopo il trigger la toglie più in fretta.',
      'The bonus comes from streaks (from 3 days in a row) and from what number tasks do beyond the target. It grows linearly: fast up to 30%, then at half speed up to the +60% cap. A single task can bring +30% at most.\n\n'
          'Rust pauses it: it grows when you skip a task and adds up, so one or two neglected tasks are enough to stop most of it. If your streaks go beyond the cap, that margin absorbs some of it.\n\n'
          'To remove it, complete the task several times in a row. Beating the target or doing it right after the trigger removes it faster.',
      'El bonus nace de las rachas (desde 3 días seguidos) y de lo que las tareas numéricas hacen más allá del objetivo. Sube de forma lineal: rápido hasta el 30%, luego a mitad de velocidad hasta el tope de +60%. Una sola tarea aporta como máximo +30%.\n\n'
          'El óxido lo pausa: crece cuando saltas una tarea y se suma, así que una o dos tareas descuidadas bastan para frenar gran parte. Si tus rachas superan el tope, ese margen absorbe un poco.\n\n'
          'Para quitarlo, completa la tarea varias veces seguidas. Superar el objetivo o hacerla justo después del disparador lo quita más rápido.',
      'Le bonus vient des séries (dès 3 jours d’affilée) et de ce que les tâches chiffrées font au-delà de l’objectif. Il monte de façon linéaire : vite jusqu’à 30 %, puis deux fois moins vite jusqu’au plafond de +60 %. Une seule tâche apporte au plus +30 %.\n\n'
          'La rouille le met en pause : elle grandit quand tu sautes une tâche et s’additionne, donc une ou deux tâches négligées suffisent à en bloquer l’essentiel. Si tes séries dépassent le plafond, cette marge en absorbe un peu.\n\n'
          'Pour l’enlever, fais la tâche plusieurs fois d’affilée. Dépasser l’objectif ou la faire juste après le déclencheur l’enlève plus vite.');
  String bonusState(int active, int paused) => _p(
      'Bonus +$active%${paused > 0 ? ', +$paused% in pausa' : ''}',
      'Bonus +$active%${paused > 0 ? ', +$paused% paused' : ''}',
      'Bonus +$active%${paused > 0 ? ', +$paused% en pausa' : ''}',
      'Bonus +$active %${paused > 0 ? ', +$paused % en pause' : ''}');

  String get chartLegendTitle => _p('Colori del grafico', 'Chart colors',
      'Colores del gráfico', 'Couleurs du graphique');
  String get chartLegendBody => _p(
      'Il colore dice quanto bonus attivo avevi in quei giorni (al netto della ruggine).',
      'The color shows how much active bonus you had around those days (after rust).',
      'El color indica cuánto bonus activo tenías en esos días (descontado el óxido).',
      'La couleur indique le bonus actif ces jours-là (après la rouille).');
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
      'Niente account, niente server: tutto è salvato solo su questo telefono. Per sicurezza, fai un backup qui sotto.',
      'No account, no servers: everything is stored on this phone only. To be safe, make a backup below.',
      'Sin cuenta ni servidores: todo se guarda solo en este teléfono. Por seguridad, haz una copia abajo.',
      'Pas de compte, pas de serveur : tout est enregistré uniquement sur ce téléphone. Par sécurité, fais une sauvegarde ci-dessous.');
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
      'Esporta backup negli appunti',
      'Copy backup to clipboard',
      'Copiar copia al portapapeles',
      'Copier la sauvegarde dans le presse-papiers');
  String get shareFailed => _p('Condivisione non riuscita', 'Share failed',
      'No se pudo compartir', 'Échec du partage');
  String get backupRestored => _p('Backup ripristinato', 'Backup restored',
      'Copia restaurada', 'Sauvegarde restaurée');
  String get backupInvalid => _p(
      'Backup non valido', 'Invalid backup', 'Copia no válida', 'Sauvegarde non valide');
  String get backupCopied => _p(
      'Backup copiato negli appunti',
      'Backup copied to clipboard',
      'Copia copiada al portapapeles',
      'Sauvegarde copiée dans le presse-papiers');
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
      'I dati su questo telefono verranno sostituiti da quelli del backup.',
      'The data on this phone will be replaced by the backup.',
      'Los datos de este teléfono se sustituirán por los de la copia.',
      'Les données de ce téléphone seront remplacées par la sauvegarde.');
  String get backupOverwriteTitle => _p(
      'Stai per sostituire i tuoi dati',
      'You are about to replace your data',
      'Vas a sustituir tus datos',
      'Tu vas remplacer tes données');
  String get backupIsEmpty => _p(
      'Questo backup è vuoto: sul telefono non resterebbe niente.',
      'This backup is empty: nothing would be left on the phone.',
      'Esta copia está vacía: no quedaría nada en el teléfono.',
      'Cette sauvegarde est vide : il ne resterait rien sur le téléphone.');
  String get backupIsOlder => _p(
      'Questo backup è più vecchio dei dati sul telefono.',
      'This backup is older than the data on the phone.',
      'Esta copia es más antigua que los datos del teléfono.',
      'Cette sauvegarde est plus ancienne que les données du téléphone.');
  String get backupIsConflict => _p(
      'Questo backup è diverso dai dati sul telefono.',
      'This backup is different from the data on the phone.',
      'Esta copia es distinta de los datos del teléfono.',
      'Cette sauvegarde est différente des données du téléphone.');
  String get backupOnPhone => _p('Su questo telefono', 'On this phone',
      'En este teléfono', 'Sur ce téléphone');
  String get backupInFile =>
      _p('Nel backup', 'In the backup', 'En la copia', 'Dans la sauvegarde');
  String get backupRowDays => _p('Giorni registrati', 'Days logged',
      'Días registrados', 'Jours enregistrés');
  String get backupReplaceAction => _p('Sostituisci i dati', 'Replace data',
      'Sustituir los datos', 'Remplacer les données');
  String get backupInvalidBody => _p(
      'Non è un backup di WAY, oppure è incompleto. I tuoi dati non sono stati toccati.',
      'This is not a WAY backup, or it is incomplete. Your data has not been touched.',
      'No es una copia de WAY o está incompleta. Tus datos no se han tocado.',
      'Ce n’est pas une sauvegarde WAY, ou elle est incomplète. Tes données n’ont pas été touchées.');
  String get backupTooNewTitle => _p('Aggiorna WAY', 'Update WAY',
      'Actualiza WAY', 'Mets WAY à jour');
  String get backupTooNewBody => _p(
      'Questo backup viene da una versione più recente dell’app. Aggiornala e riprova: i tuoi dati non sono stati toccati.',
      'This backup comes from a newer version of the app. Update it and try again: your data has not been touched.',
      'Esta copia viene de una versión más reciente de la app. Actualízala y vuelve a intentarlo: tus datos no se han tocado.',
      'Cette sauvegarde vient d’une version plus récente de l’app. Mets-la à jour et réessaie : tes données n’ont pas été touchées.');
  String get backupRestoreFailed => _p(
      'Ripristino non riuscito. I tuoi dati non sono stati toccati.',
      'Restore failed. Your data has not been touched.',
      'No se pudo restaurar. Tus datos no se han tocado.',
      'Échec de la restauration. Tes données n’ont pas été touchées.');
  String get backupUndoRestore => _p(
      'Riprendi i dati di prima del ripristino',
      'Get back the data from before the restore',
      'Recuperar los datos de antes de restaurar',
      'Récupérer les données d’avant la restauration');
  String backupUndoSub(String when) => _p('Messi da parte il $when',
      'Set aside on $when', 'Guardados el $when', 'Mises de côté le $when');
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
      'Ogni giorno oltre il 150% del target o nel primo 30% della finestra',
      'Every day over 150% of the target or in the first 30% of the window',
      'Cada día por encima del 150% del objetivo o en el primer 30% de la ventana',
      'Chaque jour au-delà de 150 % de la cible ou dans les premiers 30 % de la fenêtre');
  String get earlyInfoFoot => _p(
      'Ogni pallino è un giorno che rispetta tutto. Quando sono pieni puoi salire prima. Un giorno che non vale li svuota.',
      'Each dot is a day that meets everything. When they are full you can level up early. A day that misses empties them.',
      'Cada punto es un día que cumple todo. Cuando están llenos puedes subir antes. Un día que falla los vacía.',
      'Chaque point est un jour qui remplit tout. Quand ils sont pleins, tu peux monter plus tôt. Un jour manqué les vide.');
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
  String get reasonOverTarget => _p('Ogni giorno oltre il 150% del target',
      'Every day over 150% of the target',
      'Cada día por encima del 150% del objetivo',
      'Chaque jour au-delà de 150 % de la cible');
  String get reasonWindow => _p('Ogni giorno nel primo 30% della finestra',
      'Every day in the first 30% of the window',
      'Cada día en el primer 30% de la ventana',
      'Chaque jour dans les premiers 30 % de la fenêtre');
  String get reasonOverOrWindow => _p(
      'Ogni giorno +50% sul target o nel primo 30% della finestra',
      'Every day +50% on target or in the first 30% of the window',
      'Cada día +50% sobre el objetivo o en el primer 30% de la ventana',
      'Chaque jour +50 % sur la cible ou dans les premiers 30 % de la fenêtre');
  String reasonStandard(int n) => _p('$n riuscite: requisiti consolidati',
      '$n successes: requirements consolidated',
      '$n logros: requisitos consolidados',
      '$n réussites : critères consolidés');
  String earlyOrWait(int n) => _p(
      'Puoi salire adesso o aspettare: alla soglia piena mancano $n ${n == 1 ? 'riuscita' : 'riuscite'}.',
      'Level up now or wait: $n ${n == 1 ? 'success' : 'successes'} left to the full threshold.',
      'Sube ahora o espera: faltan $n ${n == 1 ? 'logro' : 'logros'} para el umbral completo.',
      'Monte maintenant ou attends : il reste $n ${n == 1 ? 'réussite' : 'réussites'} avant le seuil complet.');
  String get ctaLevelUp => _p('Sali di livello', 'Level up', 'Subir de nivel',
      'Monter de niveau');
  String get ctaLater => _p('Più tardi', 'Later', 'Más tarde', 'Plus tard');
  String suggestedTargetNote(String v) => _p(
      'Negli ultimi giorni non sei mai sceso sotto $v: il nuovo target parte da qui.',
      'Lately you never went below $v: the new target starts there.',
      'Últimamente nunca bajaste de $v: el nuevo objetivo parte de ahí.',
      'Ces derniers jours tu n’es jamais descendu sous $v : la nouvelle cible part de là.');

  String get bonusLabel => _p('BONUS COSTANZA', 'CONSISTENCY BONUS',
      'BONUS DE CONSTANCIA', 'BONUS DE RÉGULARITÉ');
  String get levelUpNow => _p('Sali ora', 'Level up now', 'Sube ya', 'Monte maintenant');
  String get hintRaiseTarget => _p(
      'Superi spesso il target: alzalo.',
      'You often beat the target: raise it.',
      'Superas a menudo el objetivo: súbelo.',
      'Tu dépasses souvent la cible : augmente-la.');
  String get hintNarrowWindow => _p(
      'Sei tempestivo: restringi la finestra.',
      "You're quick: narrow the window.",
      'Eres puntual: reduce la ventana.',
      'Tu es rapide : resserre la fenêtre.');
  String get hintHarderCriteria => _p(
      'Sei regolare: aggiungi o irrigidisci un requisito.',
      "You're consistent: add or tighten a requirement.",
      'Eres constante: añade o endurece un requisito.',
      'Tu es régulier : ajoute ou durcis un critère.');
  String get flashEarlyUpgrade => _p('Sembra facile: puoi salire di livello',
      'Looks easy: you can level up', 'Parece fácil: puedes subir de nivel',
      'Ça a l\'air facile : tu peux monter de niveau');
  String get yesterdayReview => _p('Ieri — rivedi', 'Yesterday — review',
      'Ayer — revisar', 'Hier — revoir');
  String get reviewSubtitle => _p(
      'Rivaluta a mente fredda · entro stasera',
      'Reassess with a clear head · by tonight',
      'Revalora con calma · antes de esta noche',
      'Réévalue à tête reposée · avant ce soir');
  String get relapseToday =>
      _p('Ricaduta oggi', 'Relapsed today', 'Recaída hoy', 'Rechute aujourd’hui');
  String cleanStreak(int days, String reward) => _p(
      'Pulito · ${days}g · +$reward',
      'Clean · ${days}d · +$reward',
      'Limpio · ${days}d · +$reward',
      'Propre · ${days}j · +$reward');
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
      'Oggi non è previsto nulla in questo ambiente.',
      'Nothing scheduled in this environment today.',
      'Hoy no hay nada previsto en este entorno.',
      'Rien de prévu dans cet environnement aujourd’hui.');

  String get emptyAllDoneTitle => _p('Tutto fatto per oggi',
      'All done for today', 'Todo hecho por hoy', 'Tout est fait pour aujourd’hui');
  String get emptyAllDoneBody => _p(
      'Trovi le task completate in «Tutte».',
      'You can find your completed tasks under “All”.',
      'Encuentras las tareas completadas en «Todas».',
      'Retrouve les tâches terminées dans « Toutes ».');
  String get emptyLaterTitle => _p('Niente da fare in questo momento',
      'Nothing to do right now', 'Nada que hacer ahora mismo',
      'Rien à faire pour le moment');
  String emptyLaterBody(String time) => _p(
      'La prossima task si apre alle $time. In «Tutte» vedi l\'intera giornata.',
      'Your next task opens at $time. See the whole day under “All”.',
      'La próxima tarea se abre a las $time. En «Todas» ves todo el día.',
      'La prochaine tâche s’ouvre à $time. Vois toute la journée dans « Toutes ».');
  String get emptyHiddenTitle => _p('Hai nascosto le task rimaste',
      'You hid the remaining tasks', 'Has ocultado las tareas restantes',
      'Tu as masqué les tâches restantes');
  String get emptyHiddenBody => _p(
      'Tocca l\'occhio in alto per rivederle.',
      'Tap the eye above to show them again.',
      'Toca el ojo de arriba para volver a verlas.',
      'Touche l’œil en haut pour les revoir.');
  String get emptyClosedTitle => _p('Orario finito per oggi',
      'Time is up for today', 'Se acabó el horario de hoy',
      'L’horaire du jour est terminé');
  String get emptyClosedBody => _p(
      'Le task rimaste oggi non si possono più completare. Le vedi in «Tutte».',
      'The remaining tasks can no longer be completed today. See them under “All”.',
      'Las tareas restantes ya no se pueden completar hoy. Las ves en «Todas».',
      'Les tâches restantes ne peuvent plus être faites aujourd’hui. Vois-les dans « Toutes ».');

  // --- trend ---
  String get healthy =>
      _p('SENZA RUGGINE', 'NO RUST', 'SIN ÓXIDO', 'SANS ROUILLE');
  String get backToToday => _p('Oggi', 'Today', 'Hoy', 'Aujourd’hui');
  String perPoint(int n) => _p('1 punto = $n g', '1 point = $n d',
      '1 punto = $n d', '1 point = $n j');
  String daysCut(int n) => _p('${n}g', '${n}d', '${n}d', '${n}j');
  // Cambio d'ambiente segnato sui grafici.
  String get envChangeCaps => _p('CAMBIO AMBIENTE', 'ENVIRONMENT CHANGE',
      'CAMBIO DE ENTORNO', 'CHANGEMENT D\'ENVIRONNEMENT');
  String get envRemoved => _p('ambiente eliminato', 'deleted environment',
      'entorno eliminado', 'environnement supprimé');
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
  String get trendNoCompare => _p('Ancora poco storico per un confronto',
      'Not enough history to compare yet',
      'Aún hay poco historial para comparar',
      'Pas encore assez d’historique pour comparer');
  String get trendSame =>
      _p('Uguale', 'Same', 'Igual', 'Pareil');
  String moreThan(String v) =>
      _p('$v in più', '$v more', '$v más', '$v de plus');
  String lessThan(String v) =>
      _p('$v in meno', '$v less', '$v menos', '$v de moins');
  String get pointsPerDay => _p('punti al giorno', 'points a day',
      'puntos al día', 'points par jour');
  String get lastWeek => _p('Ultimi 7 giorni', 'Last 7 days',
      'Últimos 7 días', '7 derniers jours');
  String get bonusPerDay => _p('di bonus al giorno', 'bonus a day',
      'de bonus al día', 'de bonus par jour');
  String get onAverage => _p('in media', 'on average', 'de media', 'en moyenne');
  String get metricPoints => _p('Punti', 'Points', 'Puntos', 'Points');
  String get metricBonus => 'Bonus';
  String pointsUnit(String v) =>
      _p('$v punti', '$v points', '$v puntos', '$v points');
  String chartBefore(String v) =>
      _p('prima $v', 'before $v', 'antes $v', 'avant $v');
  String chartTarget(String v) =>
      _p('target $v', 'target $v', 'objetivo $v', 'objectif $v');
  String get trendEmptyTitle => _p('Ancora nessun giorno registrato',
      'No days recorded yet', 'Aún no hay días registrados',
      'Aucun jour enregistré');
  String get trendEmptyBody => _p(
      'Completa la prima task: da qui in poi vedrai come vai.',
      'Complete your first task: from then on you will see how you are doing.',
      'Completa la primera tarea: a partir de ahí verás cómo vas.',
      'Fais ta première tâche : tu verras ensuite comment tu avances.');
  String get trendInfo => _p(
      'Il numero grande è la media dei giorni che vedi. Trascina il grafico per tornare indietro nel tempo. Oggi si vede ma non entra nelle medie, perché è ancora in corso.',
      'The big number is the average of the days you see. Drag the chart to go back in time. Today is shown but not counted in the averages, because it is still going.',
      'El número grande es la media de los días que ves. Arrastra el gráfico para ir atrás en el tiempo. Hoy se ve, pero no entra en las medias porque sigue en curso.',
      'Le grand nombre est la moyenne des jours affichés. Fais glisser le graphique pour remonter dans le temps. Aujourd’hui apparaît, mais ne compte pas dans les moyennes car la journée n’est pas finie.');
  // Legenda "Come si legge": una riga per ogni segno del grafico.
  String get chartHowTo => _p('Come si legge', 'How to read it',
      'Cómo se lee', 'Comment le lire');
  String get guideDots => _p(
      'Ogni pallino è un giorno, oppure la media di 3 o 7 giorni: lo scegli in alto.',
      'Each dot is one day, or the average of 3 or 7 days: you choose at the top.',
      'Cada punto es un día, o la media de 3 o 7 días: lo eliges arriba.',
      'Chaque point est un jour, ou la moyenne de 3 ou 7 jours : tu choisis en haut.');
  String get guideBefore => _p(
      'La media dei giorni subito prima di quelli che vedi. Se la curva sta sopra, stai facendo meglio di prima.',
      'The average of the days just before the ones you see. If the curve is above it, you are doing better than before.',
      'La media de los días justo antes de los que ves. Si la curva está por encima, vas mejor que antes.',
      'La moyenne des jours juste avant ceux affichés. Si la courbe est au-dessus, tu fais mieux qu’avant.');
  String get guideEnv => _p(
      'Hai cambiato ambiente: l’icona è quella in cui sei entrato. Tocca il punto per leggerne il nome.',
      'You changed environment: the icon is the one you moved to. Tap the point to read its name.',
      'Cambiaste de entorno: el icono es el del entorno al que pasaste. Toca el punto para leer su nombre.',
      'Tu as changé d’environnement : l’icône est celle de l’environnement rejoint. Touche le point pour lire son nom.');
  String get guideCut => _p(
      'Giorni senza dati, tolti dal grafico. Il numero dice quanti.',
      'Days without data, left out of the chart. The number says how many.',
      'Días sin datos, quitados del gráfico. El número dice cuántos.',
      'Jours sans données, retirés du graphique. Le nombre dit combien.');
  String get guideWeek => _p(
      'Inizio di una settimana, solo nella vista Giorno.',
      'Start of a week, only in the Day view.',
      'Inicio de una semana, solo en la vista Día.',
      'Début d’une semaine, seulement dans la vue Jour.');
  String get grainDay => _p('Giorno', 'Day', 'Día', 'Jour');
  String get grainThreeDays => _p('3 giorni', '3 days', '3 días', '3 jours');
  String get grainWeek => _p('Settimana', 'Week', 'Semana', 'Semaine');
  String vsDaysBefore(int n) => _p('sui $n giorni prima',
      'on the $n days before', 'que los $n días anteriores',
      'que les $n jours d’avant');
  // Corta: su una riga la card non cambia altezza passando da un livello
  // all'altro.
  String get vsRecent => _p(
      'in 2 settimane', 'in 2 weeks', 'en 2 semanas', 'en 2 semaines');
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
  String bonusPausedPart(int n) =>
      _p('$n in pausa', '$n paused', '$n en pausa', '$n en pause');
  String get bonusCarriers => _p('Chi lo porta', 'What brings it',
      'Quién lo aporta', 'Ce qui l’apporte');
  String get bonusBrakes => _p('Chi lo frena', 'What holds it back',
      'Quién lo frena', 'Ce qui le freine');
  String bonusEarned(int n) =>
      _p('+$n guadagnati', '+$n earned', '+$n ganados', '+$n gagnés');
  String bonusLost(int n) => _p('−$n per la ruggine', '−$n from rust',
      '−$n por el óxido', '−$n à cause de la rouille');
  String get bonusNoCarriers => _p(
      'Nessuna serie attiva: il bonus parte da 3 di fila.',
      'No active streak: the bonus starts at 3 in a row.',
      'Sin rachas activas: el bonus empieza con 3 seguidas.',
      'Aucune série active : le bonus commence à 3 d’affilée.');
  String get bonusNoBrakes => _p('Niente ruggine che pesa: bonus pieno.',
      'No rust weighing on it: full bonus.',
      'Sin óxido que pese: bonus completo.',
      'Aucune rouille qui pèse : bonus complet.');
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
  String get habitsRecover =>
      _p('Da recuperare', 'To recover', 'Por recuperar', 'À rattraper');
  String get habitsGrowing =>
      _p('In crescita', 'Growing', 'En alza', 'En progrès');
  String get habitsFalling => _p('In calo', 'Dropping', 'En baja', 'En baisse');
  String get habitsStable => _p('Stabili', 'Steady', 'Estables', 'Stables');
  String get habitsFresh => _p('Ancora senza confronto', 'Nothing to compare yet',
      'Aún sin comparación', 'Pas encore de comparaison');
  String get noHabitsTitle => _p('Nessuna abitudine qui', 'No habits here',
      'Ningún hábito aquí', 'Aucune habitude ici');
  String get noHabitsBody => _p(
      'Aggiungi una task a questo ambiente o al Core.',
      'Add a task to this environment or to the Core.',
      'Añade una tarea a este entorno o al Core.',
      'Ajoute une tâche à ce lieu ou au Core.');
  String avgOnTarget(String avg, String target) => _p(
      'media $avg, target $target', 'avg $avg, target $target',
      'media $avg, obj. $target', 'moy. $avg, obj. $target');
  String timesPct(int pct) => _p('$pct% delle volte', '$pct% of the time',
      '$pct% de las veces', '$pct % du temps');
  String cleanDays(int n) => _p(
      n == 1 ? '1 giorno pulito' : '$n giorni puliti',
      n == 1 ? '1 clean day' : '$n clean days',
      n == 1 ? '1 día limpio' : '$n días limpios',
      n == 1 ? '1 jour sans' : '$n jours sans');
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
      days == 1 ? 'Domani sei al picco: è quando resistere vale di più.'
          : 'Fra $days giorni sei al picco: è quando resistere vale di più.',
      days == 1 ? 'You peak tomorrow: that is when holding on is worth the most.'
          : 'You peak in $days days: that is when holding on is worth the most.',
      days == 1 ? 'Mañana llegas al pico: es cuando más vale resistir.'
          : 'En $days días llegas al pico: es cuando más vale resistir.',
      days == 1 ? 'Demain tu es au pic : c’est là que tenir vaut le plus.'
          : 'Dans $days jours tu es au pic : c’est là que tenir vaut le plus.');
  String get peakNow => _p('Sei al picco: oggi resistere vale più che mai.',
      'You are at the peak: holding on is worth the most today.',
      'Estás en el pico: hoy resistir vale más que nunca.',
      'Tu es au pic : tenir vaut plus que jamais aujourd’hui.');
  String get peakPassed => _p(
      'Il picco è alle spalle: ogni giorno pesa un po’ meno.',
      'The peak is behind you: each day weighs a little less.',
      'El pico quedó atrás: cada día pesa un poco menos.',
      'Le pic est derrière toi : chaque jour pèse un peu moins.');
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
  String get milestoneEnd => _p('Fine dell’astinenza', 'End of the abstinence',
      'Fin de la abstinencia', 'Fin de l’abstinence');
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
      'Unisce le $n varianti di questa abitudine.',
      'Merges the $n variants of this habit.',
      'Une las $n variantes de este hábito.',
      'Regroupe les $n variantes de cette habitude.');

  // --- wizard creazione (condiviso task_wizard / first_run) ---
  String taskCreated(String name) => _p('Task creata: $name',
      'Task created: $name', 'Tarea creada: $name', 'Tâche créée : $name');
  String get wizStepRecognition =>
      _p('Riconoscimento', 'Recognition', 'Reconocimiento', 'Reconnaissance');
  String get wizStepDuration =>
      _p('Durata', 'Duration', 'Duración', 'Durée');
  String get wizStepCriteria =>
      _p('Criteri', 'Criteria', 'Criterios', 'Critères');
  String get wizStepType => _p('Tipologia', 'Type', 'Tipo', 'Type');
  String get wizSubRecognition => _p(
      "Come si chiama e come la riconosci in un colpo d'occhio.",
      "What it's called and how you recognize it at a glance.",
      'Cómo se llama y cómo la reconoces de un vistazo.',
      'Comment elle s’appelle et comment tu la reconnais d’un coup d’œil.');
  String get wizSubDuration => _p(
      "Nei giorni che scegli WAY se l'aspetta. Negli altri no.",
      'On the days you choose, WAY expects it. Not on the others.',
      'En los días que elijas, WAY la espera. En los demás no.',
      'Les jours que tu choisis, WAY l’attend. Pas les autres.');
  String get wizSubCriteria => _p(
      'Ogni condizione che aggiungi rende la task più impegnativa.',
      'Each condition you add makes the task more demanding.',
      'Cada condición que añades hace la tarea más exigente.',
      'Chaque condition ajoutée rend la tâche plus exigeante.');
  String get wizSubType => _p("Come si registra l'esecuzione ogni giorno.",
      'How you log it each day.', 'Cómo registras su ejecución cada día.',
      'Comment tu la consignes chaque jour.');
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
  String get kindMaintainSub => _p('Intatta finché non la infrangi',
      'Intact until you break it', 'Intacta hasta que la rompas',
      'Intacte jusqu’à ce que tu la brises');
  String get kindAbstinence =>
      _p('Astinenza', 'Abstinence', 'Abstinencia', 'Abstinence');
  String get kindAbstinenceSub => _p('Il valore è nel non ricadere',
      'The value is in not relapsing', 'El valor está en no recaer',
      'La valeur est de ne pas rechuter');
  String get kindCompleteDesc => _p(
      'Task senza gradazione: o è rispettata o no.',
      'Task with no gradation: either met or not.',
      'Tarea sin gradación: o se cumple o no.',
      'Tâche sans gradation : elle est remplie ou non.');
  String get kindMeasureDesc => _p(
      'La quantità dice la qualità: ore di studio, pagine, uscite.',
      'The amount tells the quality: study hours, pages, outings.',
      'La cantidad dice la calidad: horas de estudio, páginas, salidas.',
      'La quantité dit la qualité : heures d’étude, pages, sorties.');
  String get kindMaintainDesc => _p(
      'Parte completata e resta valida finché non infrangi una delle '
          'condizioni (i criteri del passo precedente). Alla prima infrazione '
          'la giornata è persa.',
      'Starts complete and stays valid until you break one of the conditions '
          '(the criteria from the previous step). At the first breach the day '
          'is lost.',
      'Empieza completada y sigue válida hasta que rompes una de las '
          'condiciones (los criterios del paso anterior). A la primera '
          'infracción el día se pierde.',
      'Commence remplie et reste valide jusqu’à ce que tu brises une des '
          'conditions (les critères de l’étape précédente). À la première '
          'entorse, la journée est perdue.');
  String get kindAbstinenceDesc => _p(
      'Ogni giorno pulito conta. Il punteggio cresce nella fase critica '
          'iniziale e poi si stabilizza: scegli quanto dura.',
      'Every clean day counts. The score grows in the initial critical phase '
          'then stabilizes: choose how long it lasts.',
      'Cada día limpio cuenta. La puntuación crece en la fase crítica inicial '
          'y luego se estabiliza: elige cuánto dura.',
      'Chaque jour propre compte. Le score croît dans la phase critique '
          'initiale puis se stabilise : choisis sa durée.');
  String get rewardSystem => _p('SISTEMA DI RICOMPENSA', 'REWARD SYSTEM',
      'SISTEMA DE RECOMPENSA', 'SYSTÈME DE RÉCOMPENSE');
  String get rewardLinear => _p('Lineare', 'Linear', 'Lineal', 'Linéaire');
  String get rewardLinearSub => _p('Attrito costante', 'Constant friction',
      'Fricción constante', 'Friction constante');
  String get rewardExp =>
      _p('Esponenziale', 'Exponential', 'Exponencial', 'Exponentielle');
  String get rewardExpSub => _p('Attrito crescente', 'Growing friction',
      'Fricción creciente', 'Friction croissante');
  String get rewardLinearDesc => _p(
      'Ogni unità in più vale quanto la precedente. Adatto quando continuare '
          "non costa fatica aggiuntiva: uscire con gli amici una volta in più.",
      'Each extra unit is worth the same as the previous. Good when continuing '
          'costs no extra effort: going out with friends one more time.',
      'Cada unidad extra vale igual que la anterior. Útil cuando continuar no '
          'cuesta esfuerzo extra: salir con amigos una vez más.',
      'Chaque unité en plus vaut autant que la précédente. Utile quand '
          'continuer ne coûte pas d’effort en plus : sortir une fois de plus.');
  String get rewardExpDesc => _p(
      'Ogni unità in più vale più della precedente. Adatto quando la fatica '
          "cresce: la quinta ora di studio non è la prima.",
      'Each extra unit is worth more than the previous. Good when effort '
          "grows: the fifth study hour isn't the first.",
      'Cada unidad extra vale más que la anterior. Útil cuando el esfuerzo '
          'crece: la quinta hora de estudio no es la primera.',
      'Chaque unité en plus vaut plus que la précédente. Utile quand l’effort '
          'croît : la cinquième heure d’étude n’est pas la première.');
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
  String get tfFixed => _p('Timeframe fisso', 'Fixed timeframe',
      'Horario fijo', 'Créneau fixe');
  String get tfFixedSub => _p('Giorni e orario stabiliti', 'Set days and hours',
      'Días y horas definidos', 'Jours et heures définis');
  String get tfCodep =>
      _p('Codipendenza', 'Codependency', 'Codependencia', 'Codépendance');
  String get tfCodepSub => _p(
      'Si sblocca al completamento di un\'altra task',
      'Unlocks when another task is done',
      'Se desbloquea al completar otra tarea',
      'Se débloque quand une autre tâche est faite');
  String get codepTrigger => _p('TASK TRIGGER', 'TRIGGER TASK',
      'TAREA DISPARADORA', 'TÂCHE DÉCLENCHEUSE');
  String get codepTriggerHint => _p(
      'Quale completamento apre la finestra?',
      'Which completion opens the window?',
      '¿Qué finalización abre la ventana?',
      'Quelle réalisation ouvre la fenêtre ?');
  String get codepWindow => _p('FINESTRA', 'WINDOW', 'VENTANA', 'FENÊTRE');
  String get codepDaysLabel => _p('GIORNI', 'DAYS', 'DÍAS', 'JOURS');
  String get codepDaysHint => _p(
      'Solo nei giorni in cui e\' attivo il trigger.',
      'Only on days when the trigger is active.',
      'Solo los días en que el disparador está activo.',
      'Seulement les jours où le déclencheur est actif.');
  String get triggerNeededByDependent => _p(
      'Serve a una task codipendente in questo ambiente.',
      'Needed by a codependent task in this environment.',
      'La necesita una tarea codependiente en este entorno.',
      'Nécessaire à une tâche codépendante dans cet environnement.');
  String triggerAutoAdded(String name) => _p(
      'Aggiunto anche il trigger «$name»',
      'Trigger "$name" added too',
      'También se añadió el disparador «$name»',
      'Déclencheur « $name » ajouté aussi');
  String get codepNoTriggers => _p(
      'Serve almeno una task Completa o Numero gia\' esistente da usare come trigger.',
      'You need at least one existing Complete or Number task to use as a trigger.',
      'Necesitas al menos una tarea Completa o Número ya existente como disparador.',
      'Il faut au moins une tâche Complète ou Nombre déjà existante comme déclencheur.');
  String get codepNoTriggersYet => _p(
      'Non hai ancora una task da cui farla dipendere: creala qui, poi torni a questa.',
      'You don’t have a task for it to depend on yet: create it here, then come back to this one.',
      'Aún no tienes una tarea de la que dependa: créala aquí y luego vuelves a esta.',
      'Tu n’as pas encore de tâche dont la faire dépendre : crée-la ici, puis reviens à celle-ci.');
  String get codepCreateTrigger => _p('Crea una nuova task', 'Create a new task',
      'Crear una tarea nueva', 'Créer une nouvelle tâche');
  String codepCreatingTrigger(String dependent) => _p(
      'Stai creando la task che sbloccherà "$dependent". Starà negli stessi posti; quando hai finito torni lì.',
      'You’re creating the task that will unlock “$dependent”. It will live in the same places; you’ll go back there when you’re done.',
      'Estás creando la tarea que desbloqueará «$dependent». Estará en los mismos lugares; al terminar vuelves allí.',
      'Tu crées la tâche qui débloquera « $dependent ». Elle sera aux mêmes endroits ; à la fin, tu y reviens.');
  String codepDesc(String trigger, String window) => _p(
      'Dopo aver completato "$trigger" hai $window per completare questa task. Fuori dalla finestra non vale, e nei giorni senza "$trigger" la task e\' neutra.',
      'After you complete "$trigger" you have $window to complete this task. Outside the window it doesn\'t count, and on days without "$trigger" the task is neutral.',
      'Tras completar "$trigger" tienes $window para completar esta tarea. Fuera de la ventana no cuenta, y los días sin "$trigger" la tarea es neutra.',
      'Après avoir fait "$trigger", tu as $window pour faire cette tâche. Hors de la fenêtre ça ne compte pas, et les jours sans "$trigger" la tâche est neutre.');
  String winMinutes(int m) => _p('$m min', '$m min', '$m min', '$m min');
  String winHours(int h) => _p('${h}h', '${h}h', '${h}h', '${h}h');
  String codepWaiting(String trigger) => _p('In attesa di $trigger',
      'Waiting for $trigger', 'Esperando $trigger', 'En attente de $trigger');
  String codepOpenUntil(String time) => _p(
      'Finestra aperta · chiude $time',
      'Window open · closes $time',
      'Ventana abierta · cierra $time',
      'Fenêtre ouverte · ferme $time');
  /// Timer compatto della finestra aperta (entra anche nelle card strette).
  String codepTimer(String left, String time) => '$left · $time';
  String get codepUnlocked => _p('Sbloccata oggi', 'Unlocked today',
      'Desbloqueada hoy', 'Débloquée aujourd’hui');
  String get winNoLimit =>
      _p('Nessun limite', 'No limit', 'Sin límite', 'Sans limite');
  String get winNoLimitSub => _p('Fino a fine giornata', 'Until end of day',
      'Hasta el final del día', 'Jusqu’à la fin de la journée');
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
      'Verranno ripristinati criteri, tipo e timeframe del livello precedente.',
      'Criteria, type and timeframe of the previous level will be restored.',
      'Se restaurarán criterios, tipo y horario del nivel anterior.',
      'Les critères, le type et le créneau du niveau précédent seront restaurés.');
  String get levelDownNoHistory => _p(
      'Nessuno stato precedente salvato: verra\' solo abbassato il livello.',
      'No previous state saved: only the level will be lowered.',
      'No hay estado anterior guardado: solo se bajará el nivel.',
      'Aucun état précédent enregistré : seul le niveau sera abaissé.');
  String get levelUpAction =>
      _p('Sali di livello', 'Level up', 'Subir de nivel', 'Monter de niveau');
  String get consolidate =>
      _p('Consolida', 'Consolidate', 'Consolidar', 'Consolider');
  String get reviewTitle => _p('Review a mente fredda', 'Cold-headed review',
      'Revisión en frío', 'Revue à tête reposée');
  String get reviewExplain => _p(
      'Le correzioni valgono come se le avessi fatte ieri, a valore pieno. '
          'Possono salvare la costanza (streak) e anche spezzarla.',
      'Corrections count as if you made them yesterday, at full value. They '
          'can save your streak and can also break it.',
      'Las correcciones cuentan como si las hubieras hecho ayer, a valor '
          'completo. Pueden salvar la racha y también romperla.',
      'Les corrections comptent comme si tu les avais faites hier, à pleine '
          'valeur. Elles peuvent sauver ta série et aussi la briser.');
  String reviewYesterday(String original) => _p(
      'Ieri $original → dopo review',
      'Yesterday $original → after review',
      'Ayer $original → tras revisión',
      'Hier $original → après revue');
  String get confirmReview => _p('Conferma review', 'Confirm review',
      'Confirmar revisión', 'Confirmer la revue');
  String get statusIntact => _p('Intatta', 'Intact', 'Intacta', 'Intacte');
  String get statusCompromised => _p('Compromessa', 'Compromised',
      'Comprometida', 'Compromise');
  String get statusClean => _p('Pulito', 'Clean', 'Limpio', 'Propre');
  String get statusDone => _p('Fatto', 'Done', 'Hecho', 'Fait');
  String get statusNotDone =>
      _p('Non fatto', 'Not done', 'No hecho', 'Pas fait');

  // --- places & place wizard ---
  String get emptyHub =>
      _p("Svuota l'hub", 'Clear the hub', 'Vaciar el hub', 'Vider le hub');
  String get noActiveEnv => _p(
      'Nessun ambiente attivo: resta solo la core session',
      'No active environment: only the core session remains',
      'Sin entorno activo: solo queda la core session',
      'Aucun environnement actif : seule la core session reste');
  String get hubNote => _p(
      "Un solo ambiente per volta può essere attivo: accenderne uno spegne l'altro. "
          "Le statistiche si adattano al carico dell'ambiente attivo.",
      'Only one environment at a time can be active: turning one on turns the '
          "other off. Stats adapt to the active environment's load.",
      'Solo un entorno a la vez puede estar activo: al activar uno se apaga el '
          'otro. Las estadísticas se adaptan a la carga del entorno activo.',
      'Un seul environnement à la fois peut être actif : en activer un éteint '
          'l’autre. Les stats s’adaptent à la charge de l’environnement actif.');
  String get active => _p('Attivo', 'Active', 'Activo', 'Actif');
  String placeLoad(int load, bool core) => _p(
      '$load task · core session ${core ? "attiva" : "disattivata"}',
      '$load tasks · core session ${core ? "on" : "off"}',
      '$load tareas · core session ${core ? "activa" : "desactivada"}',
      '$load tâches · core session ${core ? "activée" : "désactivée"}');
  String get createEnv => _p('Crea un ambiente', 'Create an environment',
      'Crear un entorno', 'Créer un environnement');
  String get noEnvironments => _p('Nessun ambiente', 'No environments',
      'Sin entornos', 'Aucun environnement');
  String activeEnv(String name) => _p('Ambiente attivo: $name',
      'Active environment: $name', 'Entorno activo: $name',
      'Environnement actif : $name');
  String envCreated(String name) => _p('Ambiente creato: $name',
      'Environment created: $name', 'Entorno creado: $name',
      'Environnement créé : $name');
  String get envUpdated => _p('Ambiente aggiornato', 'Environment updated',
      'Entorno actualizado', 'Environnement mis à jour');
  String get pwStepLoad => _p('Carico', 'Load', 'Carga', 'Charge');
  String get pwSub2Recog => _p(
      'Dove sei e che periodo è. Il nome basta a distinguerlo.',
      'Where you are and what period it is. The name is enough to tell it '
          'apart.',
      'Dónde estás y qué periodo es. El nombre basta para distinguirlo.',
      'Où tu es et quelle période. Le nom suffit à le distinguer.');
  String get pwSub2Load => _p('Quali task hanno senso qui dentro.',
      'Which tasks make sense in here.', 'Qué tareas tienen sentido aquí.',
      'Quelles tâches ont du sens ici.');
  String get createEnvironment => _p("Crea l'ambiente", 'Create environment',
      'Crear el entorno', 'Créer l’environnement');
  String get envName => _p("Nome dell'ambiente", 'Environment name',
      'Nombre del entorno', 'Nom de l’environnement');
  String get envNameHint => _p('Sede - Trento, Casa, In viaggio...',
      'Office - Trento, Home, Traveling...', 'Oficina - Trento, Casa, De viaje...',
      'Bureau - Trento, Maison, En voyage...');
  String get coreSession => 'Core session';
  String get wizStepPlacement => _p('Dove', 'Where', 'Dónde', 'Où');
  String get wizSubPlacement => _p(
      'Aggiungila subito al nucleo o a un ambiente. Puoi cambiare dopo.',
      'Add it to the core or an environment now. You can change later.',
      'Añádela al núcleo o a un entorno ahora. Puedes cambiarlo luego.',
      'Ajoute-la au noyau ou à un environnement. Modifiable plus tard.');
  String get placeToCoreCaption => _p(
      'Sempre presente, in ogni ambiente.',
      'Always present, in every environment.',
      'Siempre presente, en todos los entornos.',
      'Toujours présente, dans chaque environnement.');
  String get placeEnvironments => _p('Ambienti', 'Environments', 'Entornos',
      'Environnements');
  String get placeNoneHint => _p(
      'Puoi anche non metterla da nessuna parte: resta tra le task.',
      'You can leave it unplaced: it stays among your tasks.',
      'Puedes dejarla sin asignar: queda entre tus tareas.',
      'Tu peux la laisser non placée : elle reste dans tes tâches.');
  String get tasksInEnv => _p("Task nell'ambiente", 'Tasks in the environment',
      'Tareas del entorno', 'Tâches de l’environnement');
  String get fromCore =>
      _p('Dal core', 'From the core', 'Del núcleo', 'Du noyau');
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
  String get alertRustClean => _p('Ambiente pulito: bonus pieno',
      'Clean environment: full bonus', 'Ambiente limpio: bonus completo',
      'Environnement propre : bonus complet');
  String get alertRustAbsorbed => _p('Il tuo margine la assorbe: bonus pieno',
      'Your margin absorbs it: full bonus', 'Tu margen lo absorbe: bonus completo',
      'Ta marge l’absorbe : bonus complet');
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
  String get editEnvironment => _p('Modifica ambiente', 'Edit environment',
      'Editar entorno', 'Modifier l’environnement');
  String get noTasksCreated => _p(
      'Nessuna task creata. Torna in Tasks e creane almeno una.',
      'No tasks created. Go back to Tasks and create at least one.',
      'No hay tareas creadas. Vuelve a Tasks y crea al menos una.',
      'Aucune tâche créée. Retourne dans Tasks et crées-en au moins une.');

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
      'Una task descrive cosa vuoi mantenere e a che livello di intensita\'. Gli ambienti si costruiscono sopra le task.',
      'A task describes what you want to keep up and at what intensity. Environments are built on top of tasks.',
      'Una tarea describe qué quieres mantener y con qué intensidad. Los entornos se construyen sobre las tareas.',
      'Une tâche décrit ce que tu veux maintenir et à quelle intensité. Les environnements se bâtissent sur les tâches.');
  String get myCoreSession => 'My Core Session';
  String nTasks(int n) =>
      _p('$n task', '$n task${n == 1 ? '' : 's'}', '$n tarea${n == 1 ? '' : 's'}',
          '$n tâche${n == 1 ? '' : 's'}');
  String get coreLockedDesc => _p(
      'Il nucleo che resta attivo in ogni ambiente. Si sblocca appena crei la prima task.',
      'The core that stays active in every environment. It unlocks as soon as you create your first task.',
      'El núcleo que permanece activo en cada entorno. Se desbloquea al crear tu primera tarea.',
      'Le noyau qui reste actif dans chaque environnement. Il se débloque dès ta première tâche.');
  String get dropToRemoveCore => _p(
      '↑ RILASCIA QUI PER TOGLIERE DAL NUCLEO',
      '↑ DROP HERE TO REMOVE FROM THE CORE',
      '↑ SUELTA AQUÍ PARA QUITAR DEL NÚCLEO',
      '↑ DÉPOSE ICI POUR RETIRER DU NOYAU');
  String get addShort => _p('Aggiungi', 'Add', 'Añadir', 'Ajouter');

  // --- varianti delle task ---
  String get variantsCaps =>
      _p('VARIANTI', 'VARIANTS', 'VARIANTES', 'VARIANTES');
  String variantHint(String name, int n) => _p(
      'Hai $n task "$name": uniscile come varianti della stessa abitudine, una per ambiente.',
      'You have $n "$name" tasks: merge them as variants of the same habit, one per environment.',
      'Tienes $n tareas "$name": únelas como variantes del mismo hábito, una por entorno.',
      'Tu as $n tâches « $name » : regroupe-les comme variantes de la même habitude, une par environnement.');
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
      'Puoi aggiungerla così com\'è, oppure creare una variante per questo ambiente: stessa abitudine, con orario, nome e livello propri.',
      'You can add it as it is, or create a variant for this environment: same habit, with its own time, name and level.',
      'Puedes añadirla tal cual o crear una variante para este entorno: mismo hábito, con horario, nombre y nivel propios.',
      'Tu peux l\'ajouter telle quelle, ou créer une variante pour cet environnement : même habitude, avec son horaire, son nom et son niveau.');
  String addToPlace(String place) => _p('Aggiungi a $place', 'Add to $place',
      'Añadir a $place', 'Ajouter à $place');
  String addVariantToPlace(String name, int level, String place) => _p(
      'Aggiungi "$name" (LV$level) a $place',
      'Add "$name" (LV$level) to $place',
      'Añadir "$name" (LV$level) a $place',
      'Ajouter « $name » (LV$level) à $place');
  String createVariantFor(String place) => _p('Crea una variante per $place',
      'Create a variant for $place', 'Crear una variante para $place',
      'Créer une variante pour $place');
  String get variantCreated => _p(
      'Variante creata: nome, orario e requisiti si possono sistemare per 12 ore',
      'Variant created: name, time and requirements can be adjusted for 12 hours',
      'Variante creada: nombre, horario y requisitos se pueden ajustar durante 12 horas',
      'Variante créée : nom, horaire et exigences modifiables pendant 12 heures');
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
      'Restano task separate, ognuna col suo livello e storico: nella lista Task compaiono insieme.',
      'They stay separate tasks, each with its own level and history: in the Tasks list they show up together.',
      'Siguen siendo tareas separadas, cada una con su nivel e historial: en la lista de tareas aparecen juntas.',
      'Elles restent des tâches distinctes, chacune avec son niveau et son historique : dans la liste des tâches elles apparaissent ensemble.');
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
  String variantReplaced(String name, int level, String old, int oldLevel) => _p(
      '"$name" (LV$level) prende il posto di "$old" (LV$oldLevel)',
      '"$name" (LV$level) takes the place of "$old" (LV$oldLevel)',
      '"$name" (LV$level) ocupa el lugar de "$old" (LV$oldLevel)',
      '« $name » (LV$level) remplace « $old » (LV$oldLevel)');
  String variantCovered(String name, int level) => _p(
      'In pausa: qui vale "$name" (LV$level)',
      'Paused: "$name" (LV$level) counts here',
      'En pausa: aquí cuenta "$name" (LV$level)',
      'En pause : ici compte « $name » (LV$level)');
  String variantCoveredIn(String name, int level, String place) => _p(
      'In pausa: in $place vale "$name" (LV$level)',
      'Paused: "$name" (LV$level) counts in $place',
      'En pausa: en $place cuenta "$name" (LV$level)',
      'En pause : dans $place compte « $name » (LV$level)');
  String variantDoneToday(String name, int level) => _p(
      'Già fatta oggi con "$name" (LV$level)',
      'Already done today with "$name" (LV$level)',
      'Ya hecha hoy con "$name" (LV$level)',
      'Déjà faite aujourd\'hui avec « $name » (LV$level)');
  String variantCoversCore(String name, int level) => _p(
      'Al posto di "$name" (LV$level) della Core Session',
      'Instead of "$name" (LV$level) from the Core Session',
      'En lugar de "$name" (LV$level) de la Core Session',
      'À la place de « $name » (LV$level) de la Core Session');
  String get variantUnlinked => _p('Ora è una task a sé',
      'Now a task of its own', 'Ahora es una tarea independiente',
      'C\'est maintenant une tâche à part');
  String get noPlaceShort => _p('nessun ambiente', 'no environment',
      'ningún entorno', 'aucun environnement');

  // --- sheets (dettaglio task / elimina / criterio / place) ---
  String get inCore =>
      _p('nel nucleo', 'in the core', 'en el núcleo', 'dans le noyau');
  String get outOfCore => _p('fuori dal nucleo', 'out of the core',
      'fuera del núcleo', 'hors du noyau');
  String get openDetails => _p('Apri dettagli', 'Open details',
      'Abrir detalles', 'Ouvrir les détails');
  String get removeFromCore => _p('Togli dalla Core Session',
      'Remove from Core Session', 'Quitar de la Core Session',
      'Retirer de la Core Session');
  String get addToCore => _p('Aggiungi alla Core Session', 'Add to Core Session',
      'Añadir a la Core Session', 'Ajouter à la Core Session');
  String get deleteTask =>
      _p('Elimina task', 'Delete task', 'Eliminar tarea', 'Supprimer la tâche');
  String deleteConfirm(String name) => _p('Eliminare "$name"?', 'Delete "$name"?',
      '¿Eliminar "$name"?', 'Supprimer "$name" ?');
  String get deleteBodyCore => _p(
      'Sparisce dal nucleo e dagli ambienti che la usano, insieme ai suoi '
          'criteri e al suo storico. Non si torna indietro.',
      'It disappears from the core and the environments using it, along with '
          "its criteria and history. There's no going back.",
      'Desaparece del núcleo y de los entornos que la usan, junto con sus '
          'criterios y su historial. No hay vuelta atrás.',
      'Elle disparaît du noyau et des environnements qui l’utilisent, avec ses '
          'critères et son historique. Pas de retour en arrière.');
  String get deleteBodyPlain => _p(
      'Spariscono anche i suoi criteri e il suo storico. Non si torna indietro.',
      "Its criteria and history disappear too. There's no going back.",
      'También desaparecen sus criterios y su historial. No hay vuelta atrás.',
      'Ses critères et son historique disparaissent aussi. Pas de retour en arrière.');
  String get delete => _p('Elimina', 'Delete', 'Eliminar', 'Supprimer');
  String get taskDeleted => _p('Task eliminata', 'Task deleted',
      'Tarea eliminada', 'Tâche supprimée');
  String objective(String target) => _p('Obiettivo $target', 'Target $target',
      'Objetivo $target', 'Objectif $target');
  String get noCriterion =>
      _p('Nessun criterio.', 'No criteria.', 'Sin criterios.', 'Aucun critère.');
  String get coreNote => _p(
      'Queste task valgono in ogni ambiente che tiene la core session attiva.',
      'These tasks apply in every environment that keeps the core session '
          'active.',
      'Estas tareas valen en todo entorno que mantenga la core session activa.',
      'Ces tâches valent dans tout environnement gardant la core session active.');
  String get allInCore => _p('Tutte le task sono già nel nucleo.',
      'All tasks are already in the core.', 'Todas las tareas ya están en el núcleo.',
      'Toutes les tâches sont déjà dans le noyau.');
  String get newCriterion => _p('Nuovo criterio', 'New criterion',
      'Nuevo criterio', 'Nouveau critère');
  String get editCriterion => _p('Modifica criterio', 'Edit criterion',
      'Editar criterio', 'Modifier le critère');
  String get criterionHelp => _p(
      'Una condizione verificabile: se non è vera, la giornata non conta.',
      "A verifiable condition: if it's not true, the day doesn't count.",
      'Una condición verificable: si no es cierta, el día no cuenta.',
      'Une condition vérifiable : si elle est fausse, la journée ne compte pas.');
  String get noTasks => _p('Nessuna task.', 'No tasks.', 'Sin tareas.', 'Aucune tâche.');
  String get edit => _p('Modifica', 'Edit', 'Editar', 'Modifier');
  String get activate => _p('Attiva', 'Activate', 'Activar', 'Activer');
  String get deleteEnvironment => _p('Elimina ambiente', 'Delete environment',
      'Eliminar entorno', 'Supprimer l’environnement');
  String get environmentDeleted => _p('Ambiente eliminato', 'Environment deleted',
      'Entorno eliminado', 'Environnement supprimé');

  // --- nuovo onboarding (welcome flow) ---
  String get obWelcomeKicker =>
      _p('Benvenuto', 'Welcome', 'Bienvenido', 'Bienvenue');
  String get obWelcomeTitle => _p('Non una lista da spuntare.',
      'Not a checklist to tick off.', 'No una lista que marcar.',
      'Pas une liste à cocher.');
  String get obWelcomeBody => _p(
      'Con WAY le tue abitudini lavorano insieme e crescono con te, un passo alla volta.',
      'With WAY your habits work together and grow with you, one step at a time.',
      'Con WAY tus hábitos funcionan juntos y crecen contigo, paso a paso.',
      'Avec WAY, tes habitudes fonctionnent ensemble et grandissent avec toi, pas à pas.');
  String get obStart => _p('Inizia', 'Start', 'Empezar', 'Commencer');
  String get obPickTitle => _p('Cosa vuoi costruire per primo?',
      'What do you want to build first?', '¿Qué quieres construir primero?',
      'Que veux-tu construire en premier ?');
  String get obPickBody => _p(
      'Parti da un sistema già pronto, oppure crea tu la prima task. Puoi cambiare quando vuoi.',
      'Start from a ready-made system, or create your first task yourself. You can change anytime.',
      'Empieza con un sistema ya listo o crea tú la primera tarea. Puedes cambiar cuando quieras.',
      'Pars d’un système tout prêt ou crée toi-même ta première tâche. Tu peux changer quand tu veux.');
  String get obPickOwn => _p('Parto da zero', 'Start from scratch',
      'Empiezo de cero', 'Je pars de zéro');
  String get obPickOwnSub => _p('Crei tu la prima task, passo per passo',
      'Create your own first task, step by step',
      'Creas tu primera tarea, paso a paso',
      'Tu crées ta première tâche, pas à pas');
  String get obOwnKicker => _p('La tua prima task', 'Your first task',
      'Tu primera tarea', 'Ta première tâche');
  String get obOwnTitle => _p('Una cosa sola, piccola.', 'Just one small thing.',
      'Una sola cosa, pequeña.', 'Une seule chose, petite.');
  String get obOwnBody => _p(
      'Pensa a qualcosa che vuoi fare con costanza, come leggere 10 minuti. Le dai un nome, scegli come segnarla e in quali giorni.',
      'Think of something you want to do consistently, like reading for 10 minutes. Name it, choose how to log it and on which days.',
      'Piensa en algo que quieras hacer con constancia, como leer 10 minutos. Le pones nombre, eliges cómo registrarla y qué días.',
      'Pense à quelque chose que tu veux faire régulièrement, comme lire 10 minutes. Donne-lui un nom, choisis comment la noter et quels jours.');
  String get obOwnCreate => _p('Crea la prima task', 'Create your first task',
      'Crear la primera tarea', 'Créer ma première tâche');
  String get obOwnLater => _p('Lo faccio dopo', 'I’ll do it later',
      'Lo haré luego', 'Plus tard');
  String get obPlacesKicker => _p('Core e ambienti', 'Core and environments',
      'Core y entornos', 'Core et environnements');
  String get obPlacesTitle => _p('Ogni task ha il suo posto.',
      'Every task has its place.', 'Cada tarea tiene su lugar.',
      'Chaque tâche a sa place.');
  String get obPlacesBody => _p(
      'Le task nella Core session valgono sempre. Per quelle che fai solo in certi posti o periodi, come casa o vacanza, crea un ambiente in Abitudini e attivalo quando ti serve.',
      'Tasks in the Core session always count. For the ones you only do in certain places or periods, like home or holidays, create an environment under Habits and activate it when you need it.',
      'Las tareas de la Core session valen siempre. Para las que solo haces en ciertos lugares o periodos, como casa o vacaciones, crea un entorno en Hábitos y actívalo cuando lo necesites.',
      'Les tâches de la Core session comptent toujours. Pour celles liées à un lieu ou une période, comme la maison ou les vacances, crée un environnement dans Habitudes et active-le quand il le faut.');
  String get obPlacesOk => _p('Ho capito', 'Got it', 'Entendido', 'Compris');
  String get obBack => _p('Indietro', 'Back', 'Atrás', 'Retour');
  // Consigli del wizard quando si crea la prima task.
  String get firstTaskName => _p(
      'Scegli un\'azione precisa: "Leggere 10 minuti" funziona meglio di "Leggere di più".',
      'Pick a precise action: “Read for 10 minutes” works better than “Read more”.',
      'Elige una acción concreta: «Leer 10 minutos» funciona mejor que «Leer más».',
      'Choisis une action précise : « Lire 10 minutes » marche mieux que « Lire plus ».');
  String get firstTaskKind => _p(
      'Se non sai quale scegliere, lascia la prima: la segni come fatta e basta.',
      'If you’re not sure, keep the first one: you just mark it as done.',
      'Si no sabes cuál elegir, deja la primera: solo la marcas como hecha.',
      'Si tu hésites, garde la première : tu la marques comme faite, c’est tout.');
  String get firstTaskDays => _p(
      'Abbiamo già acceso tutti i giorni: spegni quelli in cui non vuoi farla.',
      'Every day is already on: turn off the ones you want to skip.',
      'Todos los días ya están activados: desactiva los que no quieras.',
      'Tous les jours sont déjà activés : désactive ceux que tu veux sauter.');
  String get firstTaskCriteria => _p(
      'Per la prima task puoi saltare questo passo.',
      'You can skip this step for your first task.',
      'Para la primera tarea puedes saltarte este paso.',
      'Tu peux sauter cette étape pour ta première tâche.');
  String get firstTaskPlace => _p(
      'La Core session è già scelta: la task sarà attiva da subito.',
      'The Core session is already selected: the task will be active right away.',
      'La Core session ya está elegida: la tarea estará activa enseguida.',
      'La Core session est déjà choisie : la tâche sera active tout de suite.');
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
      'Un promemoria gentile al momento giusto: è la cosa che più ti fa tornare. Niente spam.',
      'A gentle reminder at the right time: it is what brings you back most. No spam.',
      'Un recordatorio amable en el momento justo: es lo que más te ayuda a volver. Sin spam.',
      'Un rappel discret au bon moment : c’est ce qui t’aide le plus à revenir. Pas de spam.');
  String get obNotifyYes => _p('Attiva i promemoria', 'Turn on reminders',
      'Activar recordatorios', 'Activer les rappels');
  String get obNotNow =>
      _p('Non ora', 'Not now', 'Ahora no', 'Pas maintenant');
  String get obPromiseKicker =>
      _p('Ci sei', "You're set", 'Ya está', 'C’est prêt');
  String get obPromiseTitle => _p('Domani ritrovi i tuoi rituali qui.',
      'Tomorrow your rituals are right here.',
      'Mañana vuelves a encontrar tus rituales aquí.',
      'Demain tu retrouves tes rituels ici.');
  String get obPromiseBody => _p(
      'Col tempo salgono di livello da soli. Oggi basta segnare la prima come fatta.',
      'Over time they level up on their own. For today, just mark the first one done.',
      'Con el tiempo suben de nivel solas. Hoy basta con marcar la primera como hecha.',
      'Avec le temps, elles montent de niveau toutes seules. Aujourd’hui, il suffit de marquer la première comme faite.');
  String get obPromiseEmptyTitle => _p('WAY è pronta per te.',
      'WAY is ready for you.', 'WAY está lista para ti.', 'WAY est prête pour toi.');
  String get obPromiseEmptyBody => _p(
      'Quando vuoi, crea la prima task in Abitudini.',
      'Create your first task under Habits whenever you like.',
      'Cuando quieras, crea la primera tarea en Hábitos.',
      'Quand tu veux, crée ta première tâche dans Habitudes.');
  String get obGo => _p('Entra in WAY', 'Enter WAY', 'Entrar en WAY', 'Entrer dans WAY');

  // --- onboarding flow & nav ---
  String get navToday => _p('Oggi', 'Today', 'Hoy', 'Aujourd’hui');
  String get navHabits => _p('Abitudini', 'Habits', 'Hábitos', 'Habitudes');
  String get navGoals => _p('Obiettivi', 'Goals', 'Objetivos', 'Objectifs');
  String get navTrend => _p('Andamento', 'Progress', 'Progreso', 'Progrès');
  String get habitsTasks => _p('Task', 'Tasks', 'Tareas', 'Tâches');
  String get habitsPlaces => _p('Ambienti', 'Places', 'Entornos', 'Lieux');

  String get signLabel => _p('SEGNO', 'SIGN', 'SIGNO', 'SIGNE');
  String get turnOnEnvBelow => _p('ACCENDI UN AMBIENTE QUI SOTTO',
      'TURN ON AN ENVIRONMENT BELOW', 'ACTIVA UN ENTORNO AQUÍ ABAJO',
      'ACTIVE UN ENVIRONNEMENT CI-DESSOUS');
  String get activeEnvCaps => _p('AMBIENTE ATTIVO', 'ACTIVE ENVIRONMENT',
      'ENTORNO ACTIVO', 'ENVIRONNEMENT ACTIF');

  String get removeFromEnv => _p("Togli dall'ambiente",
      'Remove from environment', 'Quitar del entorno',
      'Retirer de l’environnement');
  String get editTask =>
      _p('Modifica task', 'Edit task', 'Editar tarea', 'Modifier la tâche');
  String get conditionsLocked => _p(
      'Requisiti, orari e tipo sono fermi: cambiano al prossimo level up. '
          'Nome e icona si cambiano sempre.',
      'Requirements, times and type are locked: they change at the next '
          'level up. Name and icon can be changed anytime.',
      'Requisitos, horarios y tipo están fijos: cambian en la próxima subida '
          'de nivel. El nombre y el icono se cambian siempre.',
      'Exigences, horaires et type sont figés : ils changent au prochain '
          'niveau. Le nom et l’icône se changent à tout moment.');

  /// Editor fuori dalle 12 ore, per le task di cui si cambiano giorni e orari.
  String get scheduleFromTomorrow => _p(
      'Giorni e orari si cambiano quando vuoi: la modifica vale da domani. '
          'Requisiti e tipo cambiano al prossimo level up.',
      'You can change days and times whenever you like: the change starts '
          'tomorrow. Requirements and type change at the next level up.',
      'Los días y horarios se cambian cuando quieras: el cambio vale desde '
          'mañana. Los requisitos y el tipo cambian en la próxima subida de '
          'nivel.',
      'Les jours et horaires se changent quand tu veux : le changement vaut '
          'dès demain. Les exigences et le type changent au prochain niveau.');
  String get scheduleSaved => _p('Giorni e orari cambiano da domani',
      'Days and times change from tomorrow',
      'Los días y horarios cambian desde mañana',
      'Les jours et horaires changent dès demain');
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

  String get convertToDaily => _p('Converti in giornaliera', 'Convert to daily',
      'Convertir en diaria', 'Convertir en quotidienne');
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
