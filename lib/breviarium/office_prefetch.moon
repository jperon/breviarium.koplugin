-- Décisions et progression de la préparation de l'Office en fond
-- (plugin.moon) : module PUR, sans KOReader, sans SQLite, testable par la
-- spec. Il ne connaît ni fichier ni sous-processus : le parent lui passe
-- l'état (cache valide ou non, travail déjà en cours) et les lignes de
-- progression écrites par l'enfant sur le tuyau.

office_prefetch = {}

-- Pourcentage entier 0..100, borné : un enfant peut traiter plus d'unités
-- que le total estimé (les passes de rendu se succèdent sur un texte qui
-- change), le dialogue ne doit jamais afficher 101 % ni un négatif.
office_prefetch.percent = (done, total) ->
    return 0 unless total and total > 0
    p = math.floor((tonumber(done) or 0) * 100 / total + 0.5)
    math.max 0, math.min 100, p

-- Ligne de progression : « P\t<phase>\t<fait>\t<total>\n ». Le préfixe et
-- les tabulations rendent le protocole trivial à distinguer de la ligne
-- finale « OK\n » / « ERR\n<traceback> ».
office_prefetch.formatLine = (phase, done, total) ->
    "P\t#{phase}\t#{done}\t#{total}"

-- nil quand la ligne n'est pas une progression (ligne finale, bruit).
office_prefetch.parseLine = (line) ->
    phase, done, total = tostring(line)\match "^P\t([%w_]+)\t(%d+)\t(%d+)$"
    return nil unless phase
    { :phase, done: tonumber(done), total: tonumber(total) }

-- Libellé de la phase, traduit par l'appelant (_(…)) : le pourcentage est
-- ajouté après, il ne fait donc pas partie de la clé gettext.
office_prefetch.phaseLabel = (phase) ->
    if phase == "cantus"
        "Officium cum cantu conficitur…"
    else
        "Officium conficitur…"

-- Prochaine étape :
--   running : un enfant tourne déjà, on s'y rattache (jamais de second) ;
--   text    : l'office texte du jour n'est pas en cache ;
--   cantus  : le texte est valide mais l'office cum cantu demandé ne l'est pas ;
--   valid   : tout ce qui est demandé est déjà en cache.
office_prefetch.plan = (state) ->
    return "running" if state.running
    return "text" unless state.text_fresh
    return "cantus" if state.want_cantus and not state.cantus_fresh
    "valid"

-- Clé du jour local « AAAA-MM-JJ » : compare deux instants sans heures pour
-- repérer un changement de date (minuterie de minuit, reprise après veille).
office_prefetch.dayKey = (now) ->
    string.format "%04d-%02d-%02d", now.year, now.month, now.day

-- Secondes jusqu'à minuit local, c'est-à-dire jusqu'au prochain changement de
-- date : la minuterie quotidienne de plugin.moon se réarme à chaque
-- déclenchement. À minuit pile elle vaut une journée entière, jamais zéro.
office_prefetch.secondsUntilMidnight = (now) ->
    elapsed = (now.hour or 0) * 3600 + (now.min or 0) * 60 + (now.sec or 0)
    86400 - elapsed

-- Noms du dossier office à ne jamais purger après une génération réussie :
-- l'office qui vient d'être écrit, son dossier d'images cantus, et pour un
-- office cum cantu l'office texte de la même date. Ce dernier est écrit juste
-- avant par la génération texte ; sous une horloge en avance sur les mtime
-- réels (libfaketime dans l'émulateur), la purge le croirait vieux de plus de
-- trois jours et le supprimerait alors que le cum cantu vient d'être écrit.
office_prefetch.keepNames = (req) ->
    keep = {}
    name = req.path and req.path\match "[^/]+$"
    keep[name] = true if name
    if req.cantus_ctx and req.cantus_ctx.files_name
        keep[req.cantus_ctx.files_name] = true
    if req.with_cantus and req.year and req.month and req.day
        keep[string.format "%04d-%02d-%02d.html", req.year, req.month, req.day] = true
    keep

office_prefetch
