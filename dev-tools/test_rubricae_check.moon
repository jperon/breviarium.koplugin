-- -*- moonscript -*-
-- Tests rapides du contrôleur de rubriques (dev-tools/rubricae_check).
--
--     dev-tools/test_rubricae_check
--
-- Port MoonScript de dev-tools/test_rubricae_check.py. Chaque cas construit une
-- miniature de la sortie du port et vérifie soit le calendrier recalculé, soit
-- qu'une violation précise est bien signalée (cas « qui doit échouer »).
-- MOONRUN_TOOL permet de viser une copie modifiée du contrôleur (preuve que le
-- test échoue quand le code est cassé).

import concat from table

DIR = os.getenv "MOONRUN_DIR"
TOOL = os.getenv("MOONRUN_TOOL") or "#{DIR}/rubricae_check.moon"
TMP_ROOT = os.getenv("BREVIARIUM_TMP") or os.getenv("TMPDIR") or "/tmp"

rc = assert(require("moonscript").loadfile(TOOL))(true)

checks, failures = 0, 0

report = (ok, label, detail) ->
    checks += 1
    unless ok
        failures += 1
        io.stderr\write "ÉCHEC #{label}#{detail and ': ' .. detail or ''}\n"

eq = (got, expected, label) ->
    report got == expected, label, "attendu #{tostring expected}, obtenu #{tostring got}"

seq_eq = (got, expected, label) ->
    ok = #got == #expected
    if ok
        for i = 1, #expected
            if got[i] ~= expected[i]
                ok = false
                break
    report ok, label, "attendu [#{concat expected, ', '}], obtenu [#{concat got, ', '}]"

trim = (s) -> s\match "^%s*(.-)%s*$" or ""

temp_base = ->
    p = assert io.popen "mktemp -d #{TMP_ROOT}/moontools-rubricae-test.XXXXXX"
    path = trim p\read "*l"
    p\close!
    path

write_day = (base, day, title, cls, laudes={}, vesperae={}, vespers_title=nil,
             festum_domini=nil) ->
    path = "#{base}/#{day.year}/port-calcul/#{rc.iso day}"
    os.execute "mkdir -p '#{path}'"
    title_attr = ""
    if festum_domini == true
        title_attr = ' data-festum-domini="1"'
    elseif festum_domini == false
        title_attr = ' data-festum-domini="0"'
    header = (name, classis) ->
        return "" unless name and classis
        "<p><span class=\"rd\"#{title_attr}>#{name} ~ #{classis}. classis</span></p>\n"
    comms = (labels) ->
        out = {}
        for entry in *labels
            if type(entry) == "table"
                label, rank = entry[1], entry[2]
                if rank
                    out[#out + 1] = "<span class=\"ri\" data-rank=\"#{rank}\">Commemoratio #{label}</span>\n"
                else
                    out[#out + 1] = "<span class=\"ri\">Commemoratio #{label}</span>\n"
            else
                out[#out + 1] = "<span class=\"ri\">Commemoratio #{entry}</span>\n"
        concat out, ""
    write = (file, body) ->
        f = assert io.open "#{path}/#{file}", "w"
        f\write body
        f\close!
    write "Matutinum.html", header(title, cls) .. "<p>Matutinum</p>\n"
    write "Laudes.html", header(title, cls) .. comms(laudes) .. "<p>Laudes</p>\n"
    write "Vespera.html", header(vespers_title, cls) .. comms(vesperae) .. "<p>Vesperae</p>\n"
    -- Les contrôles de structure (lot 3) exigent la présence des huit Heures ;
    -- ces miniatures restent sans titre <h3>, donc les contrôles structurels
    -- s'abstiennent (ils ne jugent qu'une heure effectivement rendue).
    for hora in *{"Prima", "Tertia", "Sexta", "Nona", "Completorium"}
        write "#{hora}.html", "<p>#{hora}</p>\n"

props = (base, year, day) ->
    run = rc.YearRun base, year
    found, _ = rc.check_day run, day
    [v.prop for v in *found]

has_prop = (list, prop) ->
    for p in *list
        return true if p == prop
    false

test_calendrier_et_lecture = ->
    base = temp_base!
    eq rc.iso(rc.easter(1994)), "1994-04-03", "Pâques 1994"
    eq rc.iso(rc.easter(2011)), "2011-04-24", "Pâques 2011"
    eq rc.iso(rc.easter(2032)), "2032-03-28", "Pâques 2032"
    day = (y, m, d) -> rc.day_rubric rc.Date(y, m, d)
    for t in *{{1994, 2, 16, "feria", 1}, {1994, 4, 4, "octava", 1},
               {1994, 12, 29, "octava", 2}, {1994, 1, 3, "feria", 4},
               {1994, 12, 18, "dominica", 1}, {2024, 12, 23, "feria", 2}}
        d = day t[1], t[2], t[3]
        got = "#{d.kind}/#{d.cls}"
        eq got, "#{t[4]}/#{t[5]}", "#{t[1]}-#{t[2]}-#{t[3]} (n. rubriques)"

    sample = rc.Date 2024, 1, 16
    write_day base, sample, "In Epiphania Domini", "I", {{"S. Priscæ Virginis", "1.1"}}
    port = rc.YearRun(base, 2024).port sample
    report port ~= nil, "lecture d'une journée minimale"
    if port
        eq port.name, "In Epiphania Domini", "nom du saint"
        eq port.cls, 1, "classe du saint"
        eq port.kind, "festum", "genre du saint"
        eq port.laudes[1], "Commemoratio S. Priscæ Virginis", "commémoraison lue"
        eq port.laudes_metas[1].rank, "1.1", "classe de la commémoraison lue (data-rank)"
        eq rc.kind_of_comm(port.laudes[1]), "sanctus", "genre de la commémoraison"
    os.execute "rm -rf '#{base}'"

test_dimanche_ier = ->
    base = temp_base!
    d = rc.Date 2024, 3, 10
    write_day base, d, "S. Machabæorum Martyrum", "III"
    seq_eq props(base, 2024, d), {"dimanche-ier"}, "dimanche de I classe supplanté"
    os.execute "rm -rf '#{base}'"

test_trop_de_commemoraisons = ->
    base = temp_base!
    d = rc.Date 2024, 1, 16
    write_day base, d, "S. Marcelli Papæ et Martyris", "II",
        {"S. Priscæ Virginis et Martyris", "S. Honorati Confessoris"}
    seq_eq props(base, 2024, d), {"nb-commemorations"}, "trop de commémoraisons (n. 111 c)"
    os.execute "rm -rf '#{base}'"

test_commemoration_interdite_et_pierre_paul = ->
    base = temp_base!
    d = rc.Date 2024, 1, 16
    write_day base, d, "S. Marcelli Papæ et Martyris", "II",
        {"Feria Tertia infra Hebdomadam II post Epiphaniam"}
    seq_eq props(base, 2024, d), {"commemoration-iv"}, "férie de IV classe commémorée"
    os.execute "rm -rf '#{base}/2024'"
    write_day base, d, "In Cathedra S. Petri Apostoli", "II",
        {"S. Pauli Apostoli"}, {"S. Pauli Apostoli"}
    seq_eq props(base, 2024, d), {}, "Pierre et Paul comptent pour une seule commémoraison"
    os.execute "rm -rf '#{base}'"

test_concurrence_des_vepres = ->
    base = temp_base!
    d = rc.Date 2011, 3, 19
    write_day base, d, "S. Ioseph Sponsi B.M.V. Confessoris", "I", {}, {},
        "Dominica II in Quadragesima"
    write_day base, rc.Date(2011, 3, 20), "Dominica II in Quadragesima", "I"
    seq_eq props(base, 2011, d), {"concurrence"}, "concurrence à classe égale (n. 105)"
    os.execute "rm -rf '#{base}'"

test_purification_fete_du_seigneur = ->
    base = temp_base!
    d = rc.Date 2020, 2, 2
    write_day base, d, "In Purificatione Beatæ Mariæ Virginis", "II"
    seq_eq props(base, 2020, d), {}, "Purification = fête du Seigneur (n. 16 a)"
    os.execute "rm -rf '#{base}'"

test_fetes_du_seigneur_par_titre = ->
    -- n. 112 c : aucun office du Temps n'est une fête du Seigneur par son
    -- titre, même quand celui-ci contient « Domini », « Pentecostes » ou
    -- « Ascensionis ».
    for name in *{
        "Vigilia Ascensionis"
        "Feria IV Quattuor Temporum Pentecostes"
        "Sabbato Quattuor Temporum Pentecostes"
        "Die II infra octavam Nativitatis Domini"
        "In Octava SSmi Cordis Jesu"
        "Dominica VI post Pentecosten"
        "Dominica infra octavam Nativitatis"
    }
        report not rc.is_dominical(name), "office du Temps non fête du Seigneur : #{name}"
        report rc.is_temporal_name(name), "nom temporel reconnu : #{name}"
        report not rc.is_lord_office_112({kind: "festum", name: name}),
            "is_lord_office_112 écarte l'office du Temps : #{name}"
    report rc.is_dominical("In Transfiguratione Domini Nostri Jesu Christi"),
        "Transfiguration = fête du Seigneur"
    report rc.is_lord_office_112({kind: "festum", name: "In Dedicatione Ecclesiae"}),
        "dédicace = fête du Seigneur (n. 60)"
    report rc.is_lord_office_112({kind: "festum", name: "In Dedicatione Cathedralis Rhedonensis"}),
        "dédicace d'église = fête du Seigneur (n. 60)"
    report not rc.is_lord_office_112({kind: "festum",
        name: "In Dedicatione S. Michaëlis Archangeli"}),
        "la Dédicace de S. Michel est une fête du saint, pas du Seigneur"
    -- Tabella n. 91, nn. 3 et 5 : deux fêtes du Seigneur que le titre fait
    -- ressembler à un office du Temps.
    report rc.is_dominical("Dominica Sanctissimæ Trinitatis"),
        "Trinité = fête du Seigneur malgré le titre de dimanche"
    report rc.is_lord_office_112({kind: "dominica", name: "Dominica Sanctissimæ Trinitatis"}),
        "is_lord_office_112 reconnaît la Trinité"
    report rc.is_dominical("Die Octavæ Nativitatis Domini"),
        "jour octave de Noël = fête du Seigneur"
    report rc.is_lord_office_112({kind: "octava", name: "Die Octavæ Nativitatis Domini"}),
        "is_lord_office_112 reconnaît le jour octave de Noël"
    report not rc.is_dominical("Die II infra octavam Nativitatis Domini"),
        "un jour infra octavam n'est pas le jour octave"

test_dedicace_et_dimanche = ->
    base = temp_base!
    d = rc.Date 2024, 1, 14
    -- Notanda 3 / n. 112 b : dimanche de II classe, Ires Vêpres de la
    -- dédicace le lendemain ; aucune commémoraison du dimanche.
    write_day base, d, "Dominica II post Epiphaniam", "II", {}, {},
        "In Dedicatione Cathedralis Rhedonensis"
    write_day base, rc.Date(2024, 1, 15),
        "In Dedicatione Cathedralis Rhedonensis", "I"
    seq_eq props(base, 2024, d), {}, "dimanche + dédicace : aucune commémoraison (n. 112 b, Notanda 3)"
    os.execute "rm -rf '#{base}'"

test_dedicace_et_ascension = ->
    base = temp_base!
    d = rc.Date 2032, 5, 6
    -- n. 112 a : l'Ascension (fête du Seigneur) et la dédicace du 7 sont
    -- deux fêtes du Seigneur ; aucune commémoraison de la dédicace aux
    -- IIes Vêpres de l'Ascension.
    write_day base, d, "In Ascensione Domini", "I"
    write_day base, rc.Date(2032, 5, 7),
        "In Dedicatione Cathedralis Rhedonensis", "I"
    seq_eq props(base, 2032, d), {}, "Ascension + dédicace : aucune commémoraison (n. 112 a)"
    os.execute "rm -rf '#{base}'"

test_ferie_et_compassion = ->
    base = temp_base!
    d = rc.Date 1994, 3, 24
    -- n. 112 ne s'applique pas entre une férie du Temps et une fête
    -- mariale : la commémoraison privilégiée de la férie reste due aux
    -- Ires Vêpres de la Compassion (n. 109 e). Le contrôle doit donc
    -- toujours signaler son absence.
    write_day base, d, "Feria Quinta infra Hebdomadam Passionis", "III", {}, {},
        "Beatæ Mariæ Virginis de Compassione"
    write_day base, rc.Date(1994, 3, 25),
        "Beatæ Mariæ Virginis de Compassione", "I"
    seq_eq props(base, 1994, d), {"concurrence"}, "férie + fête mariale : commémoraison due (n. 109 e)"
    os.execute "rm -rf '#{base}'"

test_concurrence_des_defunts_indecise = ->
    base = temp_base!
    d = rc.Date 2024, 11, 2
    write_day base, d, "In Commemoratione Omnium Fidelium Defunctorum", "I", {}, {},
        "Dominica XXIV et Ultima Post Pentecosten"
    write_day base, rc.Date(2024, 11, 3),
        "Dominica XXIV et Ultima Post Pentecosten", "II"
    found, diag = rc.check_day rc.YearRun(base, 2024), d
    seq_eq [v.prop for v in *found], {}, "aucune violation pour l'office des défunts"
    has173 = false
    for line in *diag
        has173 = true if line\find "173", 1, true
    report has173, "diagnostic n. 173 présent", concat(diag, " | ")
    os.execute "rm -rf '#{base}'"

test_occurrence_du_dimanche = ->
    base = temp_base!
    d = rc.Date 2021, 8, 15
    write_day base, d, "In Assumptione Beatæ Mariæ Virginis", "I",
        {"Dominica XII Post Pentecosten"}, {"Dominica XII Post Pentecosten"}
    seq_eq props(base, 2021, d), {},
        "Assomption un dimanche : dimanche commémoré (n. 91, effet 3)"
    os.execute "rm -rf '#{base}/2021'"
    write_day base, d, "In Assumptione Beatæ Mariæ Virginis", "I"
    seq_eq props(base, 2021, d), {"occurrence-dimanche", "occurrence-dimanche"},
        "Assomption un dimanche : commémoration du dimanche omise (n. 91)"
    os.execute "rm -rf '#{base}'"

test_immaculee_conception_un_dimanche = ->
    base = temp_base!
    d = rc.Date 2024, 12, 8
    write_day base, d, "In Conceptione Immaculata Beatæ Mariæ Virginis", "I",
        {"Dominica II Adventus"}, {"Dominica II Adventus"}
    seq_eq props(base, 2024, d), {},
        "Immaculée Conception un dimanche : dimanche commémoré (n. 15)"
    os.execute "rm -rf '#{base}/2024'"
    write_day base, d, "In Conceptione Immaculata Beatæ Mariæ Virginis", "I"
    seq_eq props(base, 2024, d), {"occurrence-dimanche", "occurrence-dimanche"},
        "Immaculée Conception un dimanche : commémoration omise (n. 15)"
    os.execute "rm -rf '#{base}'"

test_fete_du_seigneur_un_dimanche = ->
    base = temp_base!
    d = rc.Date 2025, 1, 5
    write_day base, d, "Sanctissimi Nominis Iesu", "II"
    seq_eq props(base, 2025, d), {},
        "fête du Seigneur un dimanche : aucune commémoration (Notanda 1)"
    write_day base, d, "Sanctissimi Nominis Iesu", "II",
        {"Dominica II Post Epiphaniam"}, {"Dominica II Post Epiphaniam"}
    report has_prop(props(base, 2025, d), "occurrence-dimanche"),
        "fête du Seigneur un dimanche : commémoration du dimanche interdite (Notanda 1)"
    os.execute "rm -rf '#{base}'"

test_translations = ->
    articles = (list) -> [v[1] for v in *list]
    ann = rc.Date 2032, 4, 5
    seq_eq articles(rc.translation_violations(ann,
        {name: "In Annuntiatione Beatæ Mariæ Virginis", cls: 1})), {},
        "Annonciation au lundi in albis (n. 96 a)"
    seq_eq articles(rc.translation_violations(ann,
        {name: "Feria Tertia infra Hebdomadam I post Octavam Paschæ", cls: 4})),
        {"translation"}, "Annonciation absente au lundi in albis (n. 96 a)"
    seq_eq articles(rc.translation_violations(rc.Date(2032, 3, 25),
        {name: "In Annuntiatione Beatæ Mariæ Virginis", cls: 1})),
        {"translation"}, "Annonciation célébrée le 25 mars malgré la Semaine sainte (n. 96 a)"
    souls = rc.Date 2025, 11, 3
    seq_eq articles(rc.translation_violations(souls,
        {name: "In Commemoratione Omnium Fidelium Defunctorum", cls: 1})), {},
        "fidèles défunts transférés au lundi (n. 96 b)"
    seq_eq articles(rc.translation_violations(souls,
        {name: "Feria Tertia infra Hebdomadam XXII post Octavam Pentecostes", cls: 4})),
        {"translation"}, "fidèles défunts absents le lundi (n. 96 b)"

test_commemoration_ordinaire_aux_vepres = ->
    base = temp_base!
    d = rc.Date 2024, 1, 16
    write_day base, d, "S. Marcelli Papæ et Martyris", "III",
        {}, {{"S. Priscæ Virginis", "1.1"}}
    seq_eq props(base, 2024, d), {"commemoration-vespres"},
        "commémoration ordinaire aux Vêpres (n. 108)"
    os.execute "rm -rf '#{base}/2024'"
    write_day base, d, "S. Marcelli Papæ et Martyris", "III",
        {{"S. Priscæ Virginis", "1.1"}}
    seq_eq props(base, 2024, d), {},
        "commémoration ordinaire aux Laudes permise (n. 108)"
    os.execute "rm -rf '#{base}/2024'"
    write_day base, d, "S. Marcelli Papæ et Martyris", "III",
        {}, {{"In Nativitate S. Ioannis Baptistæ", "6"}}
    seq_eq props(base, 2024, d), {},
        "commémoration privilégiée (fête de I classe) admise aux Vêpres (n. 108)"
    os.execute "rm -rf '#{base}'"

test_commemoration_ordinaire_en_ier = ->
    base = temp_base!
    d = rc.Date 2024, 12, 25
    write_day base, d, "In Nativitate Domini", "I", {{"S. Anastasiæ Martyris", "1.1"}}
    seq_eq props(base, 2024, d), {"commemoration-ordinaire-ier"},
        "commémoration ordinaire en I classe (n. 111 a)"
    os.execute "rm -rf '#{base}/2024'"
    d = rc.Date 2024, 3, 19
    write_day base, d, "S. Ioseph Sponsi B.M.V. Confessoris", "I",
        {{"Feria Tertia infra Hebdomadam Passionis", "3.9"}}
    seq_eq props(base, 2024, d), {},
        "commémoration privilégiée (férie de Passion) en I classe (n. 109 e, 111 a)"
    report rc.is_privileged_commemoration(
        "Commemoratio Beatæ Mariæ Virginis de Compassione", {},
        {rank: "6.92"}),
        "une commémoration de I classe reste privilégiée (n. 109 b)"
    report not rc.is_privileged_commemoration(
        "Commemoratio Beatæ Mariæ Virginis de Compassione", {},
        {rank: "3"}),
        "une commémoration mariale de III classe est ordinaire (n. 109)"
    os.execute "rm -rf '#{base}'"

test_toute_ier_classe_est_jugee = ->
    base = temp_base!
    d = rc.Date 2024, 1, 16
    -- Fête locale de I classe (S. Melani, 19 janvier) : n. 111 a s'applique
    -- aussi aux fêtes locales, le Codex ne distinguant pas.
    write_day base, d, "S. Melanii Episcopi et Confessoris", "I",
        {{"S. Canuti Regis et Martyrum", "1.1"}}
    seq_eq props(base, 2024, d), {"commemoration-ordinaire-ier"},
        "fête locale de I classe + commémoration ordinaire (n. 111 a)"
    os.execute "rm -rf '#{base}/2024'"
    -- Cas demandé : S. Joseph de Cupertino (III classe) non privilégié,
    -- malgré le radical « ioseph » qui ne doit plus être une heuristique.
    write_day base, d, "S. Melanii Episcopi et Confessoris", "I",
        {{"S. Ioseph de Cupertino Confessoris", "3"}}
    seq_eq props(base, 2024, d), {"commemoration-ordinaire-ier"},
        "S. Joseph de Cupertino n'est pas privilégié (n. 109, 111 a)"
    os.execute "rm -rf '#{base}/2024'"
    -- Férie de Passion privilégiée (n. 109 e) : admise en I classe, fût-elle
    -- une fête locale (n. 111 a).
    d = rc.Date 2024, 3, 19
    write_day base, d, "S. Melanii Episcopi et Confessoris", "I",
        {{"Feria Tertia infra Hebdomadam Passionis", "3.9"}}
    seq_eq props(base, 2024, d), {},
        "fête locale de I classe + commémoration privilégiée (n. 109 e, 111 a)"
    os.execute "rm -rf '#{base}'"

test_classe_des_commemorations = ->
    -- La classe est lue, jamais devinée : une férie de IV classe (rang 1)
    -- n'est pas privilégiée ; une férie d'Avent (rang 2.1) l'est.
    report not rc.is_privileged_commemoration(
        "Commemoratio Feriae IV infra Hebdomadam I Adventus", {},
        {rank: "1"}),
        "férie de IV classe non privilégiée (n. 26, 109)"
    report rc.is_privileged_commemoration(
        "Commemoratio Feriae IV infra Hebdomadam I Adventus", {},
        {rank: "2.1"}),
        "férie d'Avent privilégiée (n. 109 e)"
    report rc.is_privileged_commemoration(
        "Commemoratio Dominicae XII Post Pentecosten", {}, nil),
        "dimanche privilégié sans classe (n. 109 a)"
    report rc.is_privileged_commemoration(
        "Commemoratio Diei II infra Octavam Nativitatis", {},
        {rank: "5"}),
        "jour dans l'octave de Noël privilégié (n. 109 c)"
    report not rc.is_privileged_commemoration(
        "Commemoratio Sancti Alcuini Confessoris", {}, {rank: "5.1"}),
        "fête de II classe non privilégiée (n. 109)"
    eq rc.is_privileged_commemoration(
        "Commemoratio Sancti Alcuini Confessoris", {}, nil), nil,
        "classe inconnue : le contrôle s'abstient au lieu de deviner"

test_dedicace_et_rule = ->
    -- Dédicace d'église : fête du Seigneur (Variationes n. 60), reconnue
    -- par le Rule résolu (data-festum-domini) ou, à défaut, par des phrases
    -- de titre complètes.
    report rc.is_lord_office_112({kind: "festum", name: "In Dedicatione Ecclesiae"}),
        "dédicace d'église = fête du Seigneur (phrases fermées)"
    report rc.is_lord_office_112({kind: "festum",
        name: "In Dedicatione Basilicarum Ss. Apostolorum Petri et Pauli"}),
        "dédicace de basilique = fête du Seigneur"
    report rc.is_lord_office_112({kind: "festum", name: "In Dedicatione S. Mariæ",
        festum_domini: true}),
        "Rule « Festum Domini » lu dans data-festum-domini"
    report not rc.is_lord_office_112({kind: "festum", name: "In Dedicatione S. Mariæ",
        festum_domini: false}),
        "Rule sans « Festum Domini » : pas une fête du Seigneur"
    report not rc.is_lord_office_112({kind: "festum",
        name: "In Dedicatione S. Michaëlis Archangeli"}),
        "Dédicace de S. Michel = fête du saint, non du Seigneur"

test_rule_festum_domini_dans_le_titre = ->
    base = temp_base!
    d = rc.Date 2024, 1, 16
    write_day base, d, "In Dedicatione S. Mariæ", "II", {}, {}, nil, true
    port = rc.YearRun(base, 2024).port d
    eq port.festum_domini, true, "data-festum-domini lu dans le titre"
    report rc.is_lord_office_112(port),
        "dédicace reconnue par le Rule lu (Variationes n. 60)"
    os.execute "rm -rf '#{base}/2024'"
    write_day base, d, "In Dedicatione S. Michaëlis", "II", {}, {}, nil, false
    port = rc.YearRun(base, 2024).port d
    eq port.festum_domini, false, "absence de Festum Domini lue dans le titre"
    report not rc.is_lord_office_112(port),
        "Rule sans Festum Domini : fête du saint, non du Seigneur"
    os.execute "rm -rf '#{base}'"

test_apotres_et_defunts_par_phrase = ->
    eq rc.apostle_office("S. Petri Nolasci Confessoris"), nil,
        "S. Pierre Nolasco n'est pas l'Apôtre (n. 110)"
    eq rc.apostle_office("S. Pauli a Cruce Confessoris"), nil,
        "S. Paul de la Croix n'est pas l'Apôtre (n. 110)"
    eq rc.apostle_office("In Cathedra S. Petri Apostoli"), "Pauli",
        "Chaire de S. Pierre (n. 110)"
    eq rc.apostle_office("S. Petri ad Vincula"), "Pauli",
        "Liens de S. Pierre (n. 110)"
    eq rc.apostle_office("In Conversione S. Pauli Apostoli"), "Petri",
        "Conversion de S. Paul (n. 110)"
    eq rc.apostle_office("In Commemoratione S. Pauli Apostoli"), "Petri",
        "Commémoration de S. Paul (n. 110)"
    eq rc.apostle_office("SS. Apostolorum Petri et Pauli"), nil,
        "fête des deux Apôtres : pas de commémoration inséparable"
    report rc.is_all_souls_office(
        {name: "In Commemoratione Omnium Fidelium Defunctorum"}),
        "office des défunts reconnu par sa phrase complète"
    report not rc.is_all_souls_office({name: "Ss. Martyrum Defunctorum"}),
        "« defunctorum » seul ne suffit pas"
    eq rc.kind_of_title("In Commemoratione Omnium Fidelium Defunctorum"),
        "defunctorum", "kind_of_title : office des défunts"

test_commemoration_inseparable = ->
    base = temp_base!
    d = rc.Date 2024, 1, 16
    write_day base, d, "In Cathedra S. Petri Apostoli", "II",
        {"S. Pauli Apostoli"}, {"S. Pauli Apostoli"}
    seq_eq props(base, 2024, d), {},
        "S. Paul commémoré avec S. Pierre (n. 110 a)"
    os.execute "rm -rf '#{base}/2024'"
    write_day base, d, "In Cathedra S. Petri Apostoli", "II"
    seq_eq props(base, 2024, d), {"commemoration-inseparable", "commemoration-inseparable"},
        "S. Paul omis avec S. Pierre (n. 110 a)"
    eq rc.apostle_office("S. Petri Nolasci Confessoris"), nil,
        "S. Pierre Nolasco n'est pas l'Apôtre (n. 110)"
    eq rc.apostle_office("In Cathedra S. Petri Apostoli"), "Pauli",
        "la Chaire de S. Pierre demande S. Paul (n. 110)"
    os.execute "rm -rf '#{base}'"

test_commemoration_doublon = ->
    base = temp_base!
    d = rc.Date 2024, 1, 16
    write_day base, d, "S. Marcelli Papae et Martyris", "II",
        {"S. Marcelli Papae et Martyris"}
    seq_eq props(base, 2024, d), {"fete-meme-sujet"},
        "même saint que l'office commémoré (n. 95, Notanda 2)"
    os.execute "rm -rf '#{base}/2024'"
    write_day base, d, "S. Marcelli Papae et Martyris", "III",
        {"S. Priscae Virginis", "S. Priscae Virginis"}
    seq_eq props(base, 2024, d), {"commemoration-doublon"},
        "même saint commémoré deux fois (n. 112 d)"
    os.execute "rm -rf '#{base}/2024'"
    write_day base, d, "S. Marcelli Papae et Martyris", "II",
        {"S. Priscae Virginis"}
    seq_eq props(base, 2024, d), {}, "saints distincts (n. 112 d)"
    os.execute "rm -rf '#{base}'"

test_dimanche_jour_propre = ->
    base = temp_base!
    d = rc.Date 2024, 1, 14
    write_day base, d, "Dominica II Post Epiphaniam", "II"
    seq_eq props(base, 2024, d), {},
        "le dimanche est célébré son propre jour (n. 14)"
    os.execute "rm -rf '#{base}/2024'"
    d = rc.Date 2024, 1, 15
    write_day base, d, "Dominica II Post Epiphaniam", "II"
    report has_prop(props(base, 2024, d), "dimanche-jour-propre"),
        "office du dimanche un lundi (anticipation, n. 14)"
    os.execute "rm -rf '#{base}/2024'"
    write_day base, d, "Feria Secunda infra Hebdomadam II post Epiphaniam", "IV",
        {{"Dominica II Post Epiphaniam", "5"}}
    report has_prop(props(base, 2024, d), "dimanche-jour-propre"),
        "commémoraison du dimanche un lundi (reprise, n. 14)"
    os.execute "rm -rf '#{base}/2024'"
    d = rc.Date 2024, 1, 13
    write_day base, d, "Sanctæ Mariæ Sabbato", "IV",
        {}, {{"Dominica II Post Epiphaniam", "5"}}
    report not has_prop(props(base, 2024, d), "dimanche-jour-propre"),
        "commémoraison du dimanche suivant aux Vêpres du samedi (nn. 104-105)"
    os.execute "rm -rf '#{base}'"

test_dimanche_epiphanie = ->
    base = temp_base!
    d = rc.Date 2011, 11, 13
    write_day base, d, "Dominica XXII Post Pentecosten", "II"
    seq_eq props(base, 2011, d), {},
        "numéro du dimanche après la Pentecôte (n. 18)"
    os.execute "rm -rf '#{base}/2011'"
    write_day base, d, "Dominica XXI Post Pentecosten", "II"
    report has_prop(props(base, 2011, d), "dimanche-epiphanie"),
        "numéro faux d'un dimanche après la Pentecôte (n. 18)"
    os.execute "rm -rf '#{base}/2011'"
    d = rc.Date 2011, 11, 20
    write_day base, d, "Dominica XXIV et Ultima Post Pentecosten", "II"
    seq_eq props(base, 2011, d), {},
        "dernier dimanche après la Pentecôte = XXIV (n. 18, dernier alinéa)"
    os.execute "rm -rf '#{base}/2011'"
    write_day base, d, "Dominica XXIII Post Pentecosten", "II"
    report has_prop(props(base, 2011, d), "dimanche-epiphanie"),
        "dernier dimanche non numéroté XXIV (n. 18, dernier alinéa)"
    os.execute "rm -rf '#{base}/2011'"
    d = rc.Date 2023, 11, 12
    write_day base, d, "Dominica V Post Epiphaniam", "II"
    seq_eq props(base, 2023, d), {},
        "dimanche après l'Épiphanie transféré après la Pentecôte (n. 18 b)"
    os.execute "rm -rf '#{base}/2023'"
    write_day base, d, "Dominica XXIV Post Pentecosten", "II"
    report has_prop(props(base, 2023, d), "dimanche-epiphanie"),
        "dimanche transféré numéroté à tort comme après la Pentecôte (n. 18)"
    os.execute "rm -rf '#{base}'"

test_dimanche_octave_noel = ->
    base = temp_base!
    d = rc.Date 2021, 12, 26
    write_day base, d, "Dominica Infra Octavam Nativitatis", "II",
        {{"S. Stephani Protomartyris", "5"}}
    seq_eq props(base, 2021, d), {},
        "dimanche dans l'octave avec commémoration du saint du jour (n. 69)"
    os.execute "rm -rf '#{base}/2021'"
    write_day base, d, "Dominica Infra Octavam Nativitatis", "II"
    seq_eq props(base, 2021, d), {"dimanche-octave-noel"},
        "commémoration du saint du jour omise (n. 68-69)"
    os.execute "rm -rf '#{base}/2021'"
    write_day base, d, "S. Stephani Protomartyris", "II"
    report has_prop(props(base, 2021, d), "dimanche-octave-noel"),
        "fête de II classe à la place du dimanche dans l'octave (n. 69)"
    os.execute "rm -rf '#{base}/2021'"
    d = rc.Date 2027, 12, 26
    write_day base, d, "In Nativitate S. Ioannis Baptistæ", "I",
        {{"Dominica Infra Octavam Nativitatis", "5"}},
        {{"Dominica Infra Octavam Nativitatis", "5"}}
    seq_eq props(base, 2027, d), {},
        "fête de I classe dans l'octave avec commémoration du dimanche (n. 69)"
    os.execute "rm -rf '#{base}/2027'"
    write_day base, d, "In Nativitate S. Ioannis Baptistæ", "I"
    report has_prop(props(base, 2027, d), "dimanche-octave-noel"),
        "commémoration du dimanche omise sous une fête de I classe (n. 69)"
    os.execute "rm -rf '#{base}'"

test_sainte_marie_sabbat = ->
    base = temp_base!
    d = rc.Date 2025, 11, 29
    write_day base, d, "Sanctæ Mariæ Sabbato", "IV", {}, {},
        "Dominica I Adventus"
    write_day base, rc.Date(2025, 11, 30), "Dominica I Adventus", "I"
    seq_eq props(base, 2025, d), {},
        "samedi de férie de IV classe : sainte Marie au sabbat (n. 78)"
    os.execute "rm -rf '#{base}/2025'"
    write_day base, d, "Feria Quarta infra Hebdomadam XXIV post Pentecosten", "IV"
    report has_prop(props(base, 2025, d), "sainte-marie-sabbat"),
        "férie de IV classe le samedi au lieu de sainte Marie (n. 78)"
    os.execute "rm -rf '#{base}/2025'"
    d = rc.Date 2025, 11, 28
    write_day base, d, "Sanctæ Mariæ Sabbato", "IV"
    report has_prop(props(base, 2025, d), "sainte-marie-sabbat"),
        "sainte Marie au sabbat un vendredi (n. 78)"
    os.execute "rm -rf '#{base}/2025'"
    d = rc.Date 2025, 11, 15
    write_day base, d, "S. Alberti Magni Episcopi Confessoris et Ecclesiæ Doctoris", "III"
    report not has_prop(props(base, 2025, d), "sainte-marie-sabbat"),
        "une fête de III classe l'emporte sur sainte Marie au sabbat (n. 91)"
    os.execute "rm -rf '#{base}'"
    -- n. 33 : la vigile de S. Jean-Baptiste est omise si la fête est
    -- transférée ; sainte Marie est alors légitime. 2018-06-23 est un samedi.
    d = rc.Date 2018, 6, 23
    write_day base, d, "Sanctæ Mariæ Sabbato", "IV"
    write_day base, rc.Date(2018, 6, 24), "In Nativitate S. Ioannis Baptistæ", "I"
    report has_prop(props(base, 2018, d), "sainte-marie-sabbat"),
        "vigile de S. Jean-Baptiste non transférée : sainte Marie fautive (n. 78)"
    os.execute "rm -rf '#{base}/2018'"
    write_day base, d, "Sanctæ Mariæ Sabbato", "IV"
    write_day base, rc.Date(2018, 6, 24), "Sanctissimi Cordis Iesu", "I"
    report not has_prop(props(base, 2018, d), "sainte-marie-sabbat"),
        "vigile de S. Jean-Baptiste transférée : sainte Marie légitime (n. 33, 78)"
    os.execute "rm -rf '#{base}'"

test_commemoration_fixe = ->
    base = temp_base!
    d = rc.Date 2011, 12, 29
    write_day base, d, "Diei V infra Octavam Nativitatis", "II",
        {{"S. Thomæ Cantuariensis Episcopi et Martyris", "1.1"}}
    seq_eq props(base, 2011, d), {},
        "commémoration fixe de S. Thomas à son jour (n. 68 d, 94)"
    os.execute "rm -rf '#{base}/2011'"
    write_day base, d, "Diei V infra Octavam Nativitatis", "II"
    seq_eq props(base, 2011, d), {"commemoration-fixe"},
        "commémoration fixe de S. Thomas omise (n. 68 d, 94)"
    os.execute "rm -rf '#{base}/2011'"
    d = rc.Date 2011, 12, 30
    write_day base, d, "Diei VI infra Octavam Nativitatis", "II",
        {{"S. Thomæ Cantuariensis Episcopi et Martyris", "1.1"}}
    report has_prop(props(base, 2011, d), "commemoration-fixe"),
        "commémoration fixe transportée hors de son jour (n. 94)"
    os.execute "rm -rf '#{base}/2011'"
    d = rc.Date 2011, 12, 31
    write_day base, d, "Diei VII infra Octavam Nativitatis", "II",
        {{"S. Silvestri Papæ et Confessoris", "1.1"}}
    seq_eq props(base, 2011, d), {},
        "commémoration fixe de S. Sylvestre à son jour (n. 68 e, 94)"
    os.execute "rm -rf '#{base}/2011'"
    write_day base, d, "Diei VII infra Octavam Nativitatis", "II"
    seq_eq props(base, 2011, d), {"commemoration-fixe"},
        "commémoration fixe de S. Sylvestre omise (n. 68 e, 94)"
    os.execute "rm -rf '#{base}'"

test_occurrentia_2 = ->
    base = temp_base!
    d = rc.Date 2024, 1, 14
    write_day base, d, "Dominica II Post Epiphaniam", "II",
        {{"S. Priscæ Virginis et Martyris", "3"}}
    seq_eq props(base, 2024, d), {"occurrentia-2"},
        "fête de III classe commémorée en dimanche II classe (Tabella 2)"
    os.execute "rm -rf '#{base}/2024'"
    write_day base, d, "Dominica II Post Epiphaniam", "II",
        {{"S. Hilarii Episcopi Confessoris et Ecclesiæ Doctoris", "5"}}
    seq_eq props(base, 2024, d), {},
        "fête de II classe commémorée en dimanche II classe (Tabella 5, n. 111 b)"
    os.execute "rm -rf '#{base}'"

test_occurrentia_8 = ->
    base = temp_base!
    d = rc.Date 2024, 12, 25
    write_day base, d, "In Nativitate Domini", "I",
        {{"In Nativitate S. Ioannis Baptistæ", "6"}}
    report has_prop(props(base, 2024, d), "occurrentia-8"),
        "fête de I classe commémorée au lieu d'être transférée (Tabella 6-8)"
    os.execute "rm -rf '#{base}/2024'"
    d = rc.Date 2024, 1, 16
    write_day base, d, "S. Marcelli Papæ et Martyris", "II",
        {{"In Nativitate S. Ioannis Baptistæ", "6"}}
    report not has_prop(props(base, 2024, d), "occurrentia-8"),
        "fête de I classe commémorée hors d'un jour de I classe (n. 109 b)"
    os.execute "rm -rf '#{base}/2024'"
    d = rc.Date 2011, 5, 1
    write_day base, d, "Dominica in Albis in Octava Paschæ", "I", {},
        {{"S. Ioseph Opificis", "6"}}, "Dominica in Albis in Octava Paschæ"
    write_day base, rc.Date(2011, 5, 2), "S. Ioseph Opificis", "I"
    report not has_prop(props(base, 2011, d), "occurrentia-8"),
        "commémoration du lendemain aux Vêpres, concurrence (nn. 104-105)"
    os.execute "rm -rf '#{base}'"

test_effets_laudes_seulement = ->
    -- Effets 4, 5 et 9 de la Tabella occurrentiae : la commémoration du jour
    -- inférieur ne se fait qu'aux Laudes. L'absence aux Vêpres est couverte
    -- par n. 108 (`commemoration-vespres`), l'admission aux Laudes n'est pas
    -- une violation.
    base = temp_base!
    d = rc.Date 2024, 1, 16
    write_day base, d, "S. Marcelli Papæ et Martyris", "II",
        {{"S. Priscæ Virginis et Martyris", "3"}}
    seq_eq props(base, 2024, d), {},
        "fête de III classe commémorée aux Laudes d'une fête de II classe (effet 4)"
    os.execute "rm -rf '#{base}/2024'"
    write_day base, d, "S. Marcelli Papæ et Martyris", "II", {},
        {{"S. Priscæ Virginis et Martyris", "3"}}
    seq_eq props(base, 2024, d), {"commemoration-vespres"},
        "fête de III classe commémorée aux Vêpres (effets 4-5, n. 108)"
    os.execute "rm -rf '#{base}'"

-- ---------------------------------------------------------------------------
-- Lot 3 : structure des Heures (nn. 27, 34, 79, 115, 138, 158-260)
-- ---------------------------------------------------------------------------

props_of = (list) -> [v[1] for v in *list]

has_prop3 = (list, prop) ->
    for v in *list
        return true if v[1] == prop
    false

CONCLUSION_ORATION = rc.normalized "Orémus. Deus, qui nos salvas, concéde propítius: Per Dóminum nostrum Iesum Christum Fílium tuum, qui tecum vivit et regnat in unitáte Spíritus Sancti, Deus, per ómnia sǽcula sæculórum. Amen."

mk_hour = (over={}) ->
    h = {
        rendered: true, hymn: true, capitulum: true, brief_responsory: true
        antiphons: 2, oration: true, oration_paragraph: CONCLUSION_ORATION
        oration_body: "deus qui nos salvas"
        incipit: "deus in adiutorium meum intende"
        preces: false, final_antiphon: true, divine_auxilium: true
        symbol: false, benedictus: true, magnificat: true,
        nunc_dimittis: true
        ending_fidelium: true, ending_prima: true, ending_compline: true
        commemorations: 0, commemoration_after_oration: true
    }
    for k, v in pairs over
        h[k] = v
    h

mk_hours = (over={}) ->
    out = {}
    for hora in *rc.hours
        out[hora] = mk_hour (over[hora] or {})
    out

mk_matins = (over={}) ->
    m = {
        rendered: true, nocturnes: 1, psalms: 9, lessons: 3, te_deum: false
        invitatory: true, absolutions: 1, tu_autem: 3
        responsories: {true, true, false}
    }
    for k, v in pairs over
        m[k] = v
    m

mk_port = (over={}, more={}) ->
    p = {
        name: "S. Marcelli Papæ et Martyris", cls: 3, kind: "festum"
        hours: mk_hours!, matins: mk_matins!, compline_name: nil
        laudes: {}, vesperae: {}, laudes_metas: {}, vesperae_metas: {}
    }
    for k, v in pairs over
        p[k] = v
    for k, v in pairs more
        p[k] = v
    p

incipit_for = (hora) ->
    if hora == "Matutinum"
        "domine labia mea aperies"
    elseif hora == "Completorium"
        "iube domine benedicere"
    else
        "deus in adiutorium meum intende"

test_heures_canoniques = ->
    base = temp_base!
    d = rc.Date 2024, 1, 16
    write_day base, d, "S. Marcelli Papæ et Martyris", "III"
    root = "#{base}/2024/port-calcul/#{rc.iso d}"
    report not has_prop3(rc.heures_present_violations(root), "heures-canoniques"),
        "les huit Heures sont présentes (n. 138)"
    os.execute "rm -f '#{root}/Completorium.html'"
    report has_prop3(rc.heures_present_violations(root), "heures-canoniques"),
        "Complies absente signalée (n. 138)"
    os.execute "rm -rf '#{base}'"

test_extension_ferie = ->
    d = rc.Date 2024, 1, 20
    rub = rc.day_rubric d
    rub_next = rc.day_rubric rc.add_days d, 1
    port_next = mk_port name: "Dominica III Post Epiphaniam", cls: 2,
        kind: "dominica"
    port = mk_port name: "Feria IV classis", cls: 4, kind: "feria",
        compline_name: "Dominica III Post Epiphaniam"
    seq_eq props_of(rc.extension_violations "extension-ferie", "n. 27",
        d, rub, port, rub_next, port_next), {},
        "samedi : Complies reportées au dimanche (n. 27)"
    port.compline_name = nil
    seq_eq props_of(rc.extension_violations "extension-ferie", "n. 27",
        d, rub, port, rub_next, port_next), {"extension-ferie"},
        "samedi : Complies restées au samedi (n. 27)"
    -- Régression : une fête fixe de I classe peut être absente du comput
    -- (S. Joseph un 1er mai, jour de la vigile de l'Ascension) ; ses Ires
    -- Vêpres sont lues sur l'office rendu (n. 37 a).
    report rc.next_has_first_vespers(rc.Date(2391, 5, 1),
        rc.day_rubric(rc.Date(2391, 5, 1)),
        mk_port {kind: "festum", cls: 1}),
        "fête de I classe rendue : Ires Vêpres reconnues (n. 37 a)"
    eq rc.effective_vespers_owner(
        {name: "S. Catharinæ Senensis", vespers_name: "S. Ioseph Opificis"},
        {name: "S. Ioseph Opificis"}, "day"), "next",
        "titre des Vêpres : office du lendemain reconnu"

test_extension_vigile = ->
    d = rc.Date 2024, 6, 28
    rub = rc.day_rubric d
    rub_next = rc.day_rubric rc.add_days d, 1
    port_next = mk_port name: "SS. Apostolorum Petri et Pauli", cls: 1,
        kind: "festum"
    port = mk_port name: "In Vigilia Ss. Petri et Pauli", cls: 2,
        kind: "vigilia", compline_name: "SS. Apostolorum Petri et Pauli"
    seq_eq props_of(rc.extension_violations "extension-vigile", "n. 34",
        d, rub, port, rub_next, port_next), {},
        "vigile : Complies à la fête suivante (n. 34)"
    port.compline_name = nil
    seq_eq props_of(rc.extension_violations "extension-vigile", "n. 34",
        d, rub, port, rub_next, port_next), {"extension-vigile"},
        "vigile : Complies restées à la vigile (n. 34)"

test_extension_sainte_marie = ->
    d = rc.Date 2024, 1, 20
    rub = rc.day_rubric d
    rub_next = rc.day_rubric rc.add_days d, 1
    port_next = mk_port name: "Dominica III Post Epiphaniam", cls: 2,
        kind: "dominica"
    port = mk_port name: "Sanctæ Mariæ Sabbato", cls: 4, kind: "feria",
        compline_name: "Dominica III Post Epiphaniam"
    seq_eq props_of(rc.extension_violations "extension-sainte-marie", "n. 79",
        d, rub, port, rub_next, port_next), {},
        "sainte Marie au sabbat : Complies au dimanche (n. 79)"
    port.compline_name = nil
    seq_eq props_of(rc.extension_violations "extension-sainte-marie", "n. 79",
        d, rub, port, rub_next, port_next), {"extension-sainte-marie"},
        "sainte Marie au sabbat : Complies restées au samedi (n. 79)"

test_matins_structure = ->
    d = rc.Date 2024, 1, 16
    rub = rc.day_rubric d
    port = mk_port kind: "festum", cls: 2,
        matins: mk_matins {nocturnes: 3, psalms: 9, lessons: 9,
            absolutions: 3, tu_autem: 9}
    seq_eq props_of(rc.matins_violations d, rub, port), {},
        "fête de II classe : trois nocturnes, neuf leçons (n. 161)"
    port.matins = mk_matins {nocturnes: 1, psalms: 9, lessons: 3}
    seq_eq props_of(rc.matins_violations d, rub, port),
        {"nocturnes-et-lecons"},
        "fête de II classe à un nocturne signalée (n. 161)"
    port = mk_port kind: "feria", cls: 4
    seq_eq props_of(rc.matins_violations d, rub, port), {},
        "férie : un nocturne, neuf psaumes, trois leçons (n. 162)"
    easter = rc.easter 2024
    seq_eq rc.matins_expected(easter, rc.day_rubric(easter),
        mk_port {kind: "dominica", cls: 1}), {1, 3, 3},
        "Pâques : trois psaumes et trois leçons (n. 163)"

test_te_deum = ->
    d = rc.Date 2024, 1, 16
    rub = rc.day_rubric d
    port = mk_port kind: "feria", cls: 4, matins: mk_matins {te_deum: false}
    seq_eq props_of(rc.te_deum_violations d, rub, port), {},
        "férie per annum sans Te Deum (n. 238 c)"
    port.matins.te_deum = true
    seq_eq props_of(rc.te_deum_violations d, rub, port), {"te-deum"},
        "Te Deum à une férie per annum signalé (n. 238 c)"
    port = mk_port kind: "festum", cls: 1, matins: mk_matins {te_deum: true}
    seq_eq props_of(rc.te_deum_violations d, rub, port), {},
        "Te Deum dans une fête (n. 237 c)"
    port.matins.te_deum = false
    seq_eq props_of(rc.te_deum_violations d, rub, port), {"te-deum"},
        "Te Deum omis dans une fête signalé (n. 237 c)"

test_invitatoire = ->
    d = rc.Date 2024, 1, 16
    rub = rc.day_rubric d
    port = mk_port kind: "feria", cls: 4
    seq_eq props_of(rc.invitatory_violations d, rub, port), {},
        "invitatoire au Matin (n. 182)"
    port.matins.invitatory = false
    seq_eq props_of(rc.invitatory_violations d, rub, port), {"invitatoire"},
        "invitatoire omis signalé (n. 182)"
    epi = rc.Date 2024, 1, 6
    seq_eq props_of(rc.invitatory_violations epi, rc.day_rubric(epi),
        mk_port {kind: "festum", cls: 1, matins: mk_matins {invitatory: false}}),
        {}, "Matin de l'Épiphanie sans invitatoire (n. 182)"

test_hymnes = ->
    d = rc.Date 2024, 1, 16
    rub = rc.day_rubric d
    port = mk_port kind: "feria", cls: 4
    seq_eq props_of(rc.hymn_violations d, rub, port, nil, nil, "day"), {},
        "hymnes aux huit Heures (n. 185)"
    port.hours = mk_hours {Laudes: {hymn: false}}
    seq_eq props_of(rc.hymn_violations d, rub, port, nil, nil, "day"),
        {"hymnes"}, "hymne absent aux Laudes signalé (n. 185)"

test_capitules = ->
    d = rc.Date 2024, 1, 16
    rub = rc.day_rubric d
    port = mk_port kind: "feria", cls: 4
    seq_eq props_of(rc.capitulum_violations d, rub, port, nil, nil, "day"), {},
        "capitules aux Heures (n. 240)"
    port.hours = mk_hours {Prima: {capitulum: false}}
    seq_eq props_of(rc.capitulum_violations d, rub, port, nil, nil, "day"),
        {"capitules"}, "capitule absent à Prime signalé (n. 240)"
    port = mk_port kind: "feria", cls: 4
    seq_eq props_of(rc.brief_responsory_violations d, rub, port, nil, nil, "day"),
        {}, "répons brefs aux Heures mineures (n. 243)"
    port.hours = mk_hours {Tertia: {brief_responsory: false}}
    seq_eq props_of(rc.brief_responsory_violations d, rub, port, nil, nil, "day"),
        {"capitules"}, "répons bref absent à Tierce signalé (n. 243)"

test_antiennes = ->
    d = rc.Date 2024, 1, 16
    rub = rc.day_rubric d
    port = mk_port kind: "feria", cls: 4
    seq_eq props_of(rc.antiphon_violations d, rub, port, nil, nil, "day"), {},
        "antiennes aux Heures mineures (n. 190)"
    port.hours = mk_hours {Prima: {antiphons: 0}}
    seq_eq props_of(rc.antiphon_violations d, rub, port, nil, nil, "day"),
        {"antiennes-heures"}, "antienne absente à Prime signalée (n. 190)"

test_cantiques = ->
    d = rc.Date 2024, 1, 16
    rub = rc.day_rubric d
    port = mk_port kind: "feria", cls: 4
    seq_eq props_of(rc.canticle_violations d, rub, port), {},
        "Benedictus, Magnificat, Nunc dimittis (n. 200)"
    port.hours = mk_hours {Vespera: {magnificat: false}}
    seq_eq props_of(rc.canticle_violations d, rub, port), {"cantiques"},
        "Magnificat absent signalé (n. 200)"

test_symbole = ->
    trinity = rc.add_days rc.easter(2024), 56
    port = mk_port name: "Dominica Sanctissimæ Trinitatis", cls: 1,
        kind: "dominica", hours: mk_hours {Prima: {symbol: true}}
    seq_eq props_of(rc.symbol_violations trinity, port), {},
        "Symbole athanasien à Prime le jour de la Trinité (n. 203)"
    port.hours = mk_hours {Prima: {symbol: false}}
    seq_eq props_of(rc.symbol_violations trinity, port),
        {"symbole-athanase"}, "Symbole absent le jour de la Trinité (n. 203)"
    port = mk_port hours: mk_hours {Prima: {symbol: true}}
    seq_eq props_of(rc.symbol_violations rc.Date(2024, 1, 16), port),
        {"symbole-athanase"}, "Symbole hors de la Trinité signalé (n. 203)"

test_absolutions_tu_autem = ->
    d = rc.Date 2024, 1, 16
    rub = rc.day_rubric d
    port = mk_port kind: "festum", cls: 2,
        matins: mk_matins {nocturnes: 3, psalms: 9, lessons: 9,
            absolutions: 3, tu_autem: 9}
    seq_eq props_of(rc.absolution_violations d, rub, port), {},
        "trois absolutions pour trois nocturnes (n. 208)"
    port.matins.absolutions = 2
    seq_eq props_of(rc.absolution_violations d, rub, port), {"absolutions"},
        "absolution manquante signalée (n. 208)"
    port = mk_port kind: "festum", cls: 2,
        matins: mk_matins {nocturnes: 3, psalms: 9, lessons: 9,
            absolutions: 3, tu_autem: 9}
    seq_eq props_of(rc.tu_autem_violations d, rub, port), {},
        "une conclusion par leçon (n. 216)"
    port.matins.tu_autem = 8
    seq_eq props_of(rc.tu_autem_violations d, rub, port), {"tu-autem"},
        "conclusion de leçon manquante signalée (n. 216)"

test_repons_lecons = ->
    d = rc.Date 2024, 1, 16
    rub = rc.day_rubric d
    port = mk_port kind: "festum", cls: 3,
        matins: mk_matins {lessons: 3, te_deum: true,
            responsories: {true, true, false}}
    seq_eq props_of(rc.responsory_violations d, rub, port), {},
        "pas de répons après la dernière leçon avec Te Deum (n. 226)"
    port.matins.te_deum = false
    seq_eq props_of(rc.responsory_violations d, rub, port), {"repons-lecons"},
        "répons manquant après la dernière leçon sans Te Deum (n. 226)"
    port.matins = mk_matins {lessons: 3, te_deum: false,
        responsories: {true, true, true}}
    seq_eq props_of(rc.responsory_violations d, rub, port), {},
        "trois répons sans Te Deum (n. 226)"

test_oraisons_heures = ->
    d = rc.Date 2024, 1, 16
    rub = rc.day_rubric d
    port = mk_port kind: "feria", cls: 4
    seq_eq props_of(rc.oration_violations d, rub, port, nil, nil, "day"), {},
        "oraison des Laudes aux autres Heures (n. 248)"
    port.hours = mk_hours {Sexta: {oration_body: "alia oratio"}}
    seq_eq props_of(rc.oration_violations d, rub, port, nil, nil, "day"),
        {"oraisons-heures"}, "oraison différente à Sexte signalée (n. 248)"
    port = mk_port kind: "feria", cls: 4
    port.hours = mk_hours {Prima: {oration: false}}
    seq_eq props_of(rc.oration_violations d, rub, port, nil, nil, "day"),
        {"oraisons-heures"}, "oraison absente à Prime signalée (n. 246)"
    -- n. 248, dernière phrase : aux fériés de Carême, Vêpres a une oraison
    -- propre, différente de celle des Laudes.
    lent = rc.Date 2024, 2, 21
    port = mk_port kind: "feria", cls: 3
    port.hours = mk_hours {Vespera: {oration_body: "oratio propria vespertina"}}
    seq_eq props_of(rc.oration_violations lent, rc.day_rubric(lent), port,
        nil, nil, "day"), {},
        "oraison propre des Vêpres d'une férie de Carême (n. 248)"

test_commemorations_placement = ->
    port = mk_port hours: mk_hours {Laudes: {commemorations: 1}}
    seq_eq props_of(rc.commemoration_placement_violations port), {},
        "commémoraison après l'oraison (n. 251)"
    port.hours = mk_hours {Laudes: {commemorations: 1,
        commemoration_after_oration: false}}
    seq_eq props_of(rc.commemoration_placement_violations port),
        {"commemorations-placement"},
        "commémoraison avant l'oraison signalée (n. 251)"

test_preces = ->
    d = rc.Date 2024, 2, 21
    rub = rc.day_rubric d
    port = mk_port kind: "feria", cls: 3,
        hours: mk_hours {Laudes: {preces: true}, Vespera: {preces: true}}
    seq_eq props_of(rc.preces_violations d, rub, port, "day"), {},
        "préces au mercredi de Carême (n. 260)"
    port.hours = mk_hours {Laudes: {preces: false}, Vespera: {preces: true}}
    seq_eq props_of(rc.preces_violations d, rub, port, "day"), {"preces"},
        "préces absentes aux Laudes signalées (n. 260)"
    per_annum = rc.Date 2024, 1, 16
    port = mk_port kind: "feria", cls: 4,
        hours: mk_hours {Laudes: {preces: true}}
    seq_eq props_of(rc.preces_violations per_annum,
        rc.day_rubric(per_annum), port, "day"), {"preces"},
        "préces hors du temps signalées (n. 260)"

test_initium = ->
    d = rc.Date 2024, 1, 16
    rub = rc.day_rubric d
    hours = mk_hours!
    for hora in *rc.hours
        hours[hora].incipit = incipit_for hora
    port = mk_port kind: "feria", cls: 4, hours: hours
    seq_eq props_of(rc.incipit_violations d, rub, port), {},
        "versets d'ouverture des Heures (n. 178)"
    port.hours.Laudes.incipit = "domine labia mea aperies"
    seq_eq props_of(rc.incipit_violations d, rub, port), {"initium-horarum"},
        "verset d'ouverture fautif aux Laudes (n. 178)"

test_finis = ->
    d = rc.Date 2024, 1, 16
    rub = rc.day_rubric d
    port = mk_port kind: "feria", cls: 4
    seq_eq props_of(rc.ending_violations d, rub, port), {},
        "formules de conclusion des Heures (n. 179)"
    port.hours.Prima.ending_prima = false
    seq_eq props_of(rc.ending_violations d, rub, port), {"finis-horarum"},
        "bénédiction finale de Prime absente (n. 179)"

test_antienne_finale = ->
    d = rc.Date 2024, 1, 16
    rub = rc.day_rubric d
    port = mk_port kind: "feria", cls: 4
    seq_eq props_of(rc.final_antiphon_violations d, rub, port), {},
        "antienne finale et Divinum auxilium (n. 181)"
    port.hours.Completorium.final_antiphon = false
    seq_eq props_of(rc.final_antiphon_violations d, rub, port),
        {"antienne-finale"}, "antienne finale absente signalée (n. 181)"

test_conclusion_oraisons = ->
    d = rc.Date 2024, 1, 16
    rub = rc.day_rubric d
    port = mk_port kind: "feria", cls: 4
    seq_eq props_of(rc.conclusion_violations d, rub, port), {},
        "conclusion de l'oraison du jour (n. 115)"
    port.hours = mk_hours {Laudes: {oration_paragraph: "oremus deus qui nos salvas"}}
    seq_eq props_of(rc.conclusion_violations d, rub, port),
        {"conclusion-oraisons"}, "conclusion absente signalée (n. 115)"
    -- n. 110 c : l'oraison d'un Apôtre est unie à celle de l'autre Apôtre
    -- sous une seule conclusion.
    port = mk_port name: "In Conversione S. Pauli Apostoli", cls: 1,
        kind: "festum",
        hours: mk_hours {Laudes: {oration_paragraph: "oremus deus qui nos salvas"}}
    seq_eq props_of(rc.conclusion_violations d, rub, port), {},
        "oraison d'Apôtre unie à l'autre Apôtre (n. 110 c)"

for test in *{test_calendrier_et_lecture, test_dimanche_ier,
              test_trop_de_commemoraisons, test_commemoration_interdite_et_pierre_paul,
              test_concurrence_des_vepres, test_purification_fete_du_seigneur,
              test_fetes_du_seigneur_par_titre,
              test_dedicace_et_dimanche, test_dedicace_et_ascension,
              test_ferie_et_compassion,
              test_concurrence_des_defunts_indecise,
              test_occurrence_du_dimanche, test_immaculee_conception_un_dimanche,
              test_fete_du_seigneur_un_dimanche, test_translations,
              test_commemoration_ordinaire_aux_vepres,
              test_commemoration_ordinaire_en_ier,
              test_toute_ier_classe_est_jugee,
              test_classe_des_commemorations,
              test_dedicace_et_rule,
              test_rule_festum_domini_dans_le_titre,
              test_apotres_et_defunts_par_phrase,
              test_commemoration_inseparable, test_commemoration_doublon,
              test_dimanche_jour_propre, test_dimanche_epiphanie,
              test_dimanche_octave_noel, test_sainte_marie_sabbat,
              test_commemoration_fixe, test_occurrentia_2,
              test_occurrentia_8, test_effets_laudes_seulement,
              test_heures_canoniques, test_extension_ferie,
              test_extension_vigile, test_extension_sainte_marie,
              test_matins_structure, test_te_deum, test_invitatoire,
              test_hymnes, test_capitules, test_antiennes, test_cantiques,
              test_symbole, test_absolutions_tu_autem, test_repons_lecons,
              test_oraisons_heures, test_commemorations_placement,
              test_preces, test_initium, test_finis, test_antienne_finale,
              test_conclusion_oraisons}
    test!

print "#{checks - failures}/#{checks} contrôles passés"
return failures == 0 and 0 or 1
