-- -*- moonscript -*-
-- Tests des règles de classification des erreurs DO documentées.
--
--     dev-tools/test_erreurs_do
--
-- Port MoonScript de dev-tools/test_erreurs_do.py. MOONRUN_TOOL permet de
-- viser une copie modifiée du module (preuve que le test échoue quand le
-- code est cassé).

DIR = os.getenv "MOONRUN_DIR"
TOOL = os.getenv("MOONRUN_TOOL") or "#{DIR}/erreurs_do.moon"
TMP_ROOT = os.getenv("BREVIARIUM_TMP") or os.getenv("TMPDIR") or "/tmp"

ed = assert(require("moonscript").loadfile(TOOL))(true)

checks, failures = 0, 0

report = (ok, label, detail) ->
    checks += 1
    unless ok
        failures += 1
        io.stderr\write "ÉCHEC #{label}#{detail and ': ' .. detail or ''}\n"

eq = (got, expected, label) ->
    report got == expected, label, "attendu #{tostring expected}, obtenu #{tostring got}"

check = (eid, date, hora, ref, port) ->
    eq ed.classify(date, hora, ref, port), eid,
        "#{date} #{hora} REF=#{ref} PORT=#{port}"

day_eq = (got, expected, label) ->
    keys = {}
    for k in pairs got
        keys[k] = true
    for k in pairs expected
        keys[k] = true
    for k in pairs keys
        unless got[k] == expected[k]
            report false, label, "#{k}: attendu #{tostring expected[k]}, obtenu #{tostring got[k]}"
            return
    report true, label

trim = (s) -> s\match "^%s*(.-)%s*$" or ""

temp_dir = ->
    p = assert io.popen "mktemp -d #{TMP_ROOT}/moontools-erreurs-test.XXXXXX"
    path = trim p\read "*l"
    p\close!
    path

test_luna = ->
    check ed.LUNA, "2972-01-05", "Prima", "sexta.", "vicésima octáva."
    check ed.LUNA, "2391-01-05", "Prima", "sexta.", "vicésima octáva."
    check ed.LUNA, "3792-12-31", "Prima", "secúnda.", "quinta."
    check ed.LUNA, "2972-01-05", "Prima", "Luna sexta", "Luna vicésima octáva"
    check nil, "2299-01-05", "Prima", "sexta.", "vicésima octáva."
    check nil, "2972-01-05", "Tertia", "sexta.", "vicésima octáva."
    check nil, "2972-01-05", "Prima", "Hymnus", "Hymnum"
    check nil, "2972-01-05", "Prima", "sexta.", "Kyrie eleison"

test_final_antiphon = ->
    cases = {
        {"2972-02-01", "porta", "Porta"},
        {"1913-02-01", "Ángelus Dómini nuntiávit Maríæ.",
         "Post partum, Virgo, invioláta permansísti."},
        {"2285-01-31", "Et concépit de Spíritu Sancto.",
         "Dei Génetrix, intercéde pro nobis."},
        {"2972-02-01", "Dóminum nostrum.", "Fílium tuum."},
        {"2972-02-01",
         "passiónem eius et crucem, ad resurrectiónis glóriam perducámur. " ..
         "Per eúndem Christum Dóminum nostrum.",
         "quam merúimus auctórem vitæ suscípere, Dóminum nostrum Iesum"},
    }
    for {date, ref, port} in *cases
        check ed.ANTIPHON, date, "Completorium", ref, port
    check nil, "2972-02-02", "Completorium", "porta", "Porta"
    check nil, "2972-02-01", "Vespera", "porta", "Porta"
    check nil, "2972-02-01", "Completorium", "Psalmus 4", "Psalmus 5"

test_initia_transferred = ->
    check ed.INITIA, "2008-01-12", "Matutinum",
        "Incipit Epístola prima beáti Pauli Apóstoli ad Corínthios", ""
    check ed.INITIA, "2008-01-12", "Matutinum",
        "1:1-3 1 Paulus vocátus Apóstolus Iesu Christi",
        "1:10-13 10 Obsécro autem vos fratres"
    check ed.INITIA, "1913-01-12", "Matutinum",
        "omni loco ipsórum",
        "vobis schísmata: sitis autem perfécti in eódem sensu,"
    check ed.INITIA, "2008-01-12", "Matutinum",
        "nostro. 3 Grátia vobis, et pax a Deo Patre nostro, " ..
        "et Dómino Iesu Christo.",
        "in eádem senténtia. 11 Significátum est enim mihi de vobis " ..
        "fratres mei ab iis, qui sunt Chloes, quia contentiónes sunt " ..
        "inter vos."
    check nil, "2008-01-13", "Matutinum", "1:1-3", "1:10-13"
    check nil, "2008-01-12", "Vespera", "1:1-3", "1:10-13"
    check nil, "2008-01-12", "Matutinum", "Benedicamus", "Benedicámus"

test_privileged_commemoration = ->
    port = "Commemoratio S. Ioseph Opificis Ant. Christus Dóminus fabri " ..
        "fílius putári dignátus est, allelúia."
    for date in *{"2008-05-01", "2972-04-30", "2285-04-30"}
        check ed.COMMEMORATIO, date, "Vespera", "", port
    check nil, "2008-05-02", "Vespera", "", port
    check nil, "2008-05-01", "Laudes", "", port
    check nil, "2008-05-01", "Vespera", "",
        "Commemoratio S. Andreæ Apostoli"

test_privileged_commemoration_corpus_christi = ->
    port = "Commemoratio In Nativitate S. Ioannis Baptistæ Ant. " ..
        "Ingrésso angélus Dómini, dicens: Ne timéas, Zacharías."
    ref_header = "Commemoratio: In Nativitate S. Joannis Baptistæ"
    for date in *{"3784-06-24", "4292-06-23"}
        check ed.COMMEMORATIO, date, "Vespera", ref_header, port
        check ed.COMMEMORATIO, date, "Vespera", "", port
    check nil, "2035-06-24", "Vespera", ref_header, port
    check nil, "3784-06-25", "Vespera", ref_header, port
    check nil, "4292-06-24", "Vespera", ref_header, port
    check nil, "3784-06-24", "Laudes", ref_header, port
    check nil, "4292-06-23", "Laudes", ref_header, port
    check nil, "3784-06-24", "Vespera", ref_header,
        "Commemoratio S. Gulielmi Abbatis"
    check nil, "3784-06-24", "Vespera", port, port

test_concurrence_same_class_rank = ->
    cases = {
        {"2391-05-01", "Viri Galilǽi,", "Deus, mundi ópifex,"},
        {"1940-05-01", "Exaltáte Regem regum,", "Fidélis servus"},
        {"2391-05-01", "de Tempore}", "Sanctorum}"},
        {"2391-05-01", "Salútis humánæ Sator,", "Te, Ioseph, célebrent"},
        {"2391-05-01", "Ascéndit Deus in iubilatióne,", "Ora pro nobis, sancte Ioseph,"},
        {"2391-05-01", "", "Et ipse Iesus erat incípiens"},
    }
    for {date, ref, port} in *cases
        check ed.CONCURRENCE, date, "Vespera", ref, port
    for date in *{"1964-05-06", "2043-05-06"}
        check ed.CONCURRENCE, date, "Vespera",
            "Viri Galilǽi, quid statis aspiciéntes in cælum?",
            "Domum tuam, Dómine, decet sanctitúdo in longitúdinem diérum."
    check ed.CONCURRENCE, "2011-03-19", "Vespera",
        "Visionem quam vidístis, némini dixéritis, donec a mórtuis " ..
        "resúrgat Fílius hóminis.",
        "Jacob autem génuit Joseph, virum Maríæ, de qua natus est " ..
        "Jesus, qui vocátur Christus."
    check ed.CONCURRENCE, "2017-03-25", "Vespera",
        "Visionem quam vidístis, némini dixéritis",
        "Missus est Gábriel Angelus ad Maríam Vírginem desponsátam Joseph."
    check ed.CONCURRENCE, "2024-01-06", "Vespera",
        "Dómine Iesu Christe, qui, Maríæ et Ioseph súbditus, " ..
        "domésticam vitam ineffabílibus virtútibus consecrásti",
        "Deus, qui hodiérna die Unigénitum tuum géntibus stella " ..
        "duce revelásti"
    check ed.CONCURRENCE, "2038-07-01", "Vespera",
        "Deus, qui nobis in Corde Fílii tui, nostris vulneráto peccátis",
        "Omnípotens sempitérne Deus, qui unigénitum Fílium tuum mundi " ..
        "Redemptórem constituísti, ac ejus Sánguine placári voluísti"
    check nil, "2008-05-01", "Vespera", cases[1][2], cases[1][3]
    check nil, "2391-05-02", "Vespera", cases[1][2], cases[1][3]
    check nil, "2391-04-30", "Vespera", cases[1][2], cases[1][3]
    check nil, "2391-05-01", "Laudes", cases[1][2], cases[1][3]
    check nil, "2391-05-01", "Vespera", "Psalmus 4", "Psalmus 5"
    check nil, "2011-03-20", "Vespera",
        "Visionem quam vidístis", "Jacob autem génuit Joseph"
    check nil, "2012-03-19", "Vespera",
        "Visionem quam vidístis", "Jacob autem génuit Joseph"
    check nil, "2011-03-19", "Laudes",
        "Visionem quam vidístis", "Jacob autem génuit Joseph"
    check nil, "2011-03-19", "Vespera", "Psalmus 4", "Psalmus 5"
    check nil, "2011-03-19", "Vespera",
        "Jacob autem génuit Joseph", "Visionem quam vidístis"
    check nil, "2015-01-06", "Vespera",
        "Maríæ et Ioseph súbditus", "stella duce revelásti"
    check nil, "2015-01-06", "Vespera",
        "stella duce revelásti", "Maríæ et Ioseph súbditus"
    check nil, "2039-07-01", "Vespera",
        "in Corde Fílii tui", "ejus Sánguine placári voluísti"
    check nil, "2043-05-07", "Vespera", "Viri Galilǽi",
        "Domum tuam, Dómine"

test_concurrence_day_whole_office = ->
    vespers = {{"Visionem quam vidístis, némini dixéritis",
                "Jacob autem génuit Joseph"}}
    compline = {{"Intret oratio mea", "Miserére"}}
    day_eq ed.classify_day("2011-03-19",
        {{"Vespera", vespers}, {"Completorium", compline}}),
        {vespera: ed.CONCURRENCE, completorium: ed.CONCURRENCE},
        "classify_day 2011-03-19"
    day_eq ed.classify_day("2024-01-06", {
        {"Vespera", {{"Maríæ et Ioseph súbditus", "stella duce revelásti"}}},
        {"Completorium", {{"ex Psalterio secundum diem",
                           "Psalmi et Antiphona de Dominica"}}}}),
        {vespera: ed.CONCURRENCE, completorium: ed.CONCURRENCE},
        "classify_day 2024-01-06"
    day_eq ed.classify_day("2011-03-20", {{"Vespera", vespers}}), {},
        "classify_day 2011-03-20"
    day_eq ed.classify_day("2011-03-19", {
        {"Vespera", {{"Psalmus 4", "Psalmus 5"}}},
        {"Completorium", {{"Intret oratio mea", "Intret oratio mea"}}}}), {},
        "classify_day sans marqueurs"

test_september_ember_commemoration = ->
    port = "Commemoratio: Feria Sexta Quattuor Temporum Septembris " ..
        "Ant. Ecce nomen Dómini"
    check ed.EMBER, "2035-09-21", "Vespera", "", port
    check ed.EMBER, "2026-09-25", "Vespera", "", port
    wed = "Commemoratio Feria Quarta Quattuor Temporum Septembris " ..
        "Ant. Hoc genus dæmoniórum in nullo potest exíre"
    check ed.EMBER, "4292-09-21", "Vespera", "", wed
    check ed.EMBER, "2035-09-22", "Vespera", "",
        "Commemoratio Feria Sabbato Quattuor Temporum Septembris"
    check nil, "2035-09-21", "Laudes", "", port
    check nil, "2035-09-24", "Vespera", "", port
    check nil, "2035-09-21", "Vespera", "",
        "Commemoratio S. Matthæi Apostoli"
    check nil, "4292-09-14", "Vespera", "", wed

test_transfer_ordinary_commemoration = ->
    alexander = "Commemoratio Ss. Alexandri I Papæ, Eventii et Theoduli " ..
        "Mm. ac Iuvenalis Ep. et Conf. Ant. Fíliæ Ierúsalem,"
    william = "Commemoratio S. Gulielmi Abbatis Ant. Euge, serve bone " ..
        "et fidélis,"
    for year in *{1943, 2038, 3784}
        check ed.TRANSFER, "#{year}-05-03", "Laudes", alexander, ""
        check ed.TRANSFER, "#{year}-06-25", "Laudes", william, ""
    vincent = "Commemoratio S. Vincentii Ferrerii Confessoris Ant. Euge, " ..
        "serve bone et fidélis, quia in pauca fuísti fidélis, " ..
        "supra multa te constítuam, intra in gáudium Dómini tui, " ..
        "allelúia. V. Iustum dedúxit Dóminus per vias rectas, " ..
        "allelúia. R. Et osténdit illi regnum Dei, allelúia."
    for year in *{2027, 2032}
        check ed.TRANSFER, "#{year}-04-05", "Laudes", vincent, ""
    isidore = "Commemoratio S. Isidori Episcopi Confessoris et Ecclesiæ " ..
        "Doctoris Ant. Euge, serve bone et fidélis, quia in pauca " ..
        "fuísti fidélis, supra multa te constítuam, dicit Dóminus, " ..
        "allelúia. V. Iustum dedúxit Dóminus per vias rectas, " ..
        "allelúia. R. Et osténdit illi regnum Dei, allelúia."
    check ed.TRANSFER, "2016-04-04", "Laudes", isidore, ""
    check nil, "2032-04-06", "Laudes", vincent, ""
    check nil, "2032-04-05", "Vespera", vincent, ""
    check nil, "2039-04-05", "Laudes", vincent, ""
    check nil, "2032-04-05", "Laudes", "Commemoratio S. Andreæ", ""
    check nil, "2039-05-03", "Laudes", alexander, ""
    check nil, "3784-05-03", "Vespera", alexander, ""
    check nil, "3784-05-04", "Laudes", alexander, ""
    check nil, "3784-06-26", "Laudes", william, ""
    check nil, "3784-05-03", "Laudes", "Commemoratio S. Andreæ", ""
    check nil, "3784-05-03", "Laudes", alexander,
        "Commemoratio S. Ioseph Opificis"
    check nil, "3784-06-25", "Laudes", "Psalmus 4", "Psalmus 5"
    check nil, "2016-04-05", "Laudes", isidore, ""
    check nil, "2016-04-04", "Vespera", isidore, ""
    check nil, "2016-04-04", "Laudes",
        "Commemoratio S. Isidori Ant. Ecce nomen Dómini", ""
    check nil, "2016-04-04", "Laudes", isidore, isidore
    check nil, "2016-04-04", "Laudes", isidore,
        "Commemoratio S. Andreæ"
    check nil, "2022-04-04", "Laudes", isidore, ""

test_extra_rules_module = ->
    dir = temp_dir!
    path = "#{dir}/extra.moon"
    source = [[
RULES = {
    {"extra-test", (d, h, ref, port) -> h == "vespera" and ref == "A" and port == "B"}
}
classify_day = (date_iso, hours_and_runs) ->
    return {laudes: "extra-test-day"} if date_iso == "2032-03-20"
    {}
return {RULES: RULES, classify_day: classify_day}
]]
    f = assert io.open path, "w"
    f\write source
    f\close!
    ed._load_extra path
    check "extra-test", "2020-01-01", "Vespera", "A", "B"
    check nil, "2020-01-01", "Laudes", "A", "B"
    day_eq ed.classify_day("2032-03-20", {}), {laudes: "extra-test-day"},
        "classify_day locale 2032-03-20"
    day_eq ed.classify_day("2032-03-21", {}), {}, "classify_day locale 2032-03-21"
    ed._load_extra ""
    os.execute "rm -rf '#{dir}'"
    eq #ed.extra_rules!, 0, "aucune règle locale après _load_extra ''"
    day_eq ed.classify_day("2032-03-20", {}), {}, "classify_day sans règle locale"

test_seant_transferred_magnificat_antiphon = ->
    ref = "Non licet mihi, quod volo, fácere? an óculus tuus nequam est? " ..
        "quia ego bonus sum, dicit Dóminus."
    port = "Depósuit Dóminus poténtes de sede, et exaltávit húmiles."
    for date in *{"2011-02-25", "2095-02-25"}
        check ed.SEANT, date, "Vespera", ref, port
        check ed.SEANT, date, "Vespera", "Non licet mihi,", "Depósuit Dóminus"
        check ed.SEANT, date, "Vespera",
            "quod volo, fácere? an óculus tuus nequam est? quia ego bonus",
            "poténtes de sede, et exaltávit húmiles."
        check ed.SEANT, date, "Vespera",
            "Non licet mihi, quod volo, fácere? an óculus tuus nequam est", port
    cases_2004 = {
        {"2004-02-13",
         "Hi novíssimi una hora fecérunt, et pares illos nobis fecísti, " ..
         "qui portávimus pondus diéi, et æstus.",
         "Depósuit Dóminus poténtes de sede, et exaltávit húmiles."},
        {"2004-02-13", "Hi novíssimi", "Depósuit Dóminus"},
        {"2004-02-13", "una hora fecérunt,", "poténtes de sede,"},
        {"2004-02-13",
         "pares illos nobis fecísti, qui portávimus pondus diéi, et æs",
         "exaltávit húmiles."},
        {"2004-02-19",
         "Vobis datum est nosse mystérium regni Dei, céteris autem in " ..
         "parábolis, dixit Iesus discípulis suis.",
         "Fecit Deus poténtiam in brácchio suo: dispérsit supérbos " ..
         "mente cordis sui."},
        {"2004-02-19", "Vobis datum est", "Fecit Deus"},
        {"2004-02-19", "nosse mystérium regni Dei, céteris autem", "poténtiam"},
        {"2004-02-20",
         "Vobis datum est nosse mystérium regni Dei, céteris autem in " ..
         "parábolis, dixit",
         "Depósuit Dóminus poténtes de sede, et exaltávit húmiles."},
    }
    for {date, r, p} in *cases_2004
        check ed.SEANT, date, "Vespera", r, p
    for date in *{"2093-02-13", "2093-02-19", "2093-02-20"}
        r = if date\sub(-2) == "13" then "Hi novíssimi" else "Vobis datum est"
        p = if date == "2093-02-19" then "Fecit Deus" else "Depósuit Dóminus"
        check ed.SEANT, date, "Vespera", r, p
    check nil, "2011-02-25", "Laudes", ref, port
    check nil, "2011-02-18", "Vespera", ref, port
    check nil, "2011-02-24", "Vespera", ref, port
    check nil, "4292-02-25", "Vespera", ref, port
    check nil, "2004-02-12", "Vespera",
        "Hi novíssimi", "Depósuit Dóminus"
    check nil, "2011-02-13", "Vespera",
        "Hi novíssimi", "Depósuit Dóminus"
    check nil, "2011-02-25", "Vespera", port, ref
    check nil, "2011-02-25", "Vespera", "Psalmus 4", "Psalmus 5"
    check nil, "2004-02-13", "Vespera",
        "Vobis datum est", "Depósuit Dóminus"

test_sancta_maria_epiphany_ferias = ->
    maria = "Ant. Læva ejus * sub cápite meo, et déxtera illíus " ..
        "amplexábitur me. Psalmus 112"
    feria = "Ant. Fílii Sion * exsúltent in Rege suo. Psalmus 149"
    for date in *{"2008-01-12", "2013-01-12", "2036-01-12"}
        check ed.SANCTA_MARIA, date, "Laudes", feria, maria
        check ed.SANCTA_MARIA, date, "Vespera", "", maria
        check ed.SANCTA_MARIA, date, "Matutinum",
            "Remánsit puer Jesus * in Jerúsalem, et non cognovérunt", ""
    check ed.SANCTA_MARIA, "2008-01-12", "Laudes",
        "Deus, qui hodiérna die Unigénitum tuum géntibus stella duce revelásti",
        ""
    check nil, "2008-01-13", "Laudes", feria, maria
    check nil, "2008-01-06", "Laudes", feria, maria
    check nil, "2008-01-12", "Laudes", "Psalmus 4", "Psalmus 5"
    check nil, "2008-01-12", "Laudes", maria, feria

test_vigil_laurence_over_sancta_maria = ->
    maria = "Ant. Læva ejus * sub cápite meo, et déxtera illíus " ..
        "amplexábitur me."
    vigil = "In Vigilia S. Laurentii Mart. Adésto, Dómine, " ..
        "supplicatiónibus nostris: et intercessióne beáti Lauréntii " ..
        "Mártyris tui, cujus prævenímus festivitátem"
    for date in *{"2008-08-09", "1913-08-09", "2031-08-09"}
        check ed.VIGIL_LAURENCE, date, "Laudes", maria, vigil
        check ed.VIGIL_LAURENCE, date, "Matutinum", maria, ""
        check ed.VIGIL_LAURENCE, date, "Prima", "", vigil
    check ed.VIGIL_LAURENCE, "2008-08-09", "Matutinum", "",
        "Si quis vult post me veníre, ábneget semetípsum"
    check nil, "2008-08-10", "Laudes", maria, vigil
    check nil, "2007-08-09", "Laudes", maria, vigil
    check nil, "2008-08-09", "Laudes", "Psalmus 4", "Psalmus 5"
    check nil, "2008-08-09", "Laudes", vigil, maria

test_friday_after_passion_sunday = ->
    compassion = "Hymnus Stabat Mater dolorósa Juxta crucem lacrimósa, " ..
        "Dum pendébat Fílius."
    antiphona = "Ant. Vadam ad montem * myrrhæ et ad collem thuris."
    feria = "Commemoratio Septem Dolorum B. Mariæ Virginis Ant. " ..
        "Appropinquábat autem dies festus Judæórum"
    for date in *{"2008-03-14", "2038-04-16"}
        check ed.PASSION_FRIDAY, date, "Laudes", compassion, feria
        check ed.PASSION_FRIDAY, date, "Matutinum", antiphona, ""
        check ed.PASSION_FRIDAY, date, "Vespera", antiphona, ""
    for date in *{"2008-03-13", "2038-04-15"}
        check ed.PASSION_FRIDAY, date, "Vespera", compassion, ""
        check ed.PASSION_FRIDAY, date, "Completorium", compassion, ""
    check nil, "2008-03-13", "Laudes", compassion, feria
    check nil, "2008-03-15", "Laudes", compassion, feria
    check nil, "2008-03-07", "Laudes", compassion, feria
    check nil, "2008-03-14", "Laudes", "Psalmus 4", "Psalmus 5"
    check nil, "2008-03-14", "Laudes", feria, compassion
    check nil, "2008-03-14", "Laudes", "Ant. Fílii Sion", "Ant. Læva ejus"

test_vespers_oration_from_lauds = ->
    commune = "Oratio Da, quǽsumus, omnípotens Deus: ut, qui beatórum " ..
        "Mártyrum tuórum Cornélii et Cypriáni solémnia cólimus, eórum " ..
        "apud te intercessiónibus adiuvémur."
    laudes = "Oratio Beatórum Mártyrum paritérque Pontíficum Cornélii et " ..
        "Cypriáni nos, quǽsumus, Dómine, festa tueántur."
    januarius = "Oratio Deus, qui nos ánnua sanctórum Mártyrum tuórum " ..
        "Ianuárii et Sociórum eius sollemnitáte lætíficas"
    for date in *{"2008-09-16", "2008-09-19", "2038-09-16"}
        check ed.VESPERS_ORATION, date, "Vespera", commune, laudes
        check ed.VESPERS_ORATION, date, "Vespera", commune, januarius
    check nil, "2008-09-16", "Laudes", commune, laudes
    check nil, "2008-09-16", "Vespera", laudes, commune
    check nil, "2008-09-16", "Vespera", commune, commune
    check nil, "2008-09-16", "Vespera", "Psalmus 4", "Psalmus 5"
    check nil, "2008-03-10", "Vespera", commune, laudes

test_whole_office_substitutions_by_day = ->
    day_eq ed.classify_day("2008-01-12", {
        {"Laudes", {{"Ant. Fílii Sion", "Ant. Læva ejus sub cápite meo"}}},
        {"Completorium", {{"Psalmus 4", "Psalmus 5"}}}}),
        {laudes: ed.SANCTA_MARIA, completorium: ed.SANCTA_MARIA},
        "classify_day 2008-01-12 sainte Marie"
    day_eq ed.classify_day("2008-08-09", {
        {"Matutinum", {{"Ant. Læva ejus", "In Vigilia S. Laurentii"}}}}),
        {matutinum: ed.VIGIL_LAURENCE}, "classify_day 2008-08-09 vigile"
    day_eq ed.classify_day("2008-03-14", {
        {"Laudes", {{"Stabat Mater dolorósa", "Commemoratio Septem Dolorum"}}},
        {"Vespera", {{"Vadam ad montem myrrhæ", ""}}}}),
        {laudes: ed.PASSION_FRIDAY, vespera: ed.PASSION_FRIDAY},
        "classify_day 2008-03-14 férie"
    day_eq ed.classify_day("2008-03-13", {
        {"Vespera", {{"Stabat Mater dolorósa", ""}}},
        {"Laudes", {{"Stabat Mater dolorósa", ""}}}}),
        {vespera: ed.PASSION_FRIDAY}, "classify_day 2008-03-13 veille"
    day_eq ed.classify_day("2008-01-12", {
        {"Laudes", {{"Psalmus 4", "Psalmus 5"}}}}), {},
        "classify_day 2008-01-12 sans signature"
    day_eq ed.classify_day("2008-09-16", {
        {"Vespera", {{"Da, quǽsumus, omnípotens Deus: ut,",
                      "Deus,"},
                     {"qui", ""},
                     {"beatórum", "nos ánnua sanctórum"},
                     {"solémnia cólimus", "sollemnitáte lætíficas"}}},
        {"Laudes", {{"Psalmus 4", "Psalmus 5"}}}}),
        {vespera: ed.VESPERS_ORATION},
        "classify_day 2008-09-16 oraison coupée"
    day_eq ed.classify_day("2008-03-10", {
        {"Vespera", {{"Da, quǽsumus, omnípotens Deus: ut,",
                      "Deus,"}}}}),
        {}, "classify_day 2008-03-10 férie de Carême"
    day_eq ed.classify_day("2008-01-19", {
        {"Laudes", {{"Stabat Mater dolorósa", "Commemoratio Septem Dolorum"}}}}),
        {}, "classify_day 2008-01-19 hors règles"

for test in *{test_luna, test_final_antiphon, test_initia_transferred,
              test_privileged_commemoration,
              test_privileged_commemoration_corpus_christi,
              test_concurrence_same_class_rank,
              test_concurrence_day_whole_office,
              test_september_ember_commemoration,
              test_transfer_ordinary_commemoration,
              test_extra_rules_module,
              test_seant_transferred_magnificat_antiphon,
              test_sancta_maria_epiphany_ferias,
              test_vigil_laurence_over_sancta_maria,
              test_friday_after_passion_sunday,
              test_vespers_oration_from_lauds,
              test_whole_office_substitutions_by_day}
    test!

print "#{checks - failures}/#{checks} contrôles passés"
return failures == 0 and 0 or 1
