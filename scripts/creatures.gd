class_name Creatures
extends Node3D

## T60: Der erste Gegner, die "Wicht"-Kreatur. An ein Revier gebunden (Radius REVIER_R um eine Ruine; die Tutorial-Ruine bleibt frei),
## tagsueber traege (langsam, grosse Ruhezeiten, bemerkt den Spieler erst auf 5 m), nachts aktiv (schneller, kurze Ruhe, Sicht 22 m,
## verfolgt und greift im Nahkampf an). Meidet Licht: um jede brennende Fackel (gebaut oder in der Hand) bleibt ein Radius frei, in den
## sie nicht tritt und aus dem sie weicht; im Licht greift sie nicht an. Der Spieler hat Herzen (Vitals); drei Treffer mit Axt oder Fackel
## erledigen die Kreatur, ohne Werkzeug kein Schaden. Verlust der Herzen -> Ohnmacht (siehe Vitals, World), kein Tod, kein Materialverlust.
## Die Kreatur kommt nach RESPAWN_S im Revier wieder. Alles deterministisch aus dem Seed; Zeit nur ueber advance().
## Gezeichnet als ein MultiMesh (Koerper + leuchtende Augen).

const REVIER_R := CreatureTable.ROWS[&""]["revier"]
const HP := CreatureTable.ROWS[&""]["leben"]                    ## Trefferpunkte (Axt 2, Fackel 1 je Treffer: drei Axt- oder sechs Fackeltreffer)
const FLASH_S := 0.15            ## T61: Aufblitzen nach einem Treffer
const BAR_R := 8.0               ## T61: Lebensanzeige ueber der Kreatur, solange der Spieler naeher ist
const BAR_W := 1.0
const BAR_H := 0.14
const SIGHT_NIGHT := CreatureTable.ROWS[&""]["sicht"]["nacht"]        ## nachts: Sichtweite
const SIGHT_DAY := CreatureTable.ROWS[&""]["sicht"]["tag"]           ## tags: bemerkt den Spieler erst hier
const LOSE := CreatureTable.ROWS[&""]["verlust"]               ## Verfolgung endet jenseits davon
const SPEED_DAY := CreatureTable.ROWS[&""]["tempo"]["streifen_tag"]
const SPEED_NIGHT := CreatureTable.ROWS[&""]["tempo"]["streifen_nacht"]
const SPEED_CHASE_NIGHT := CreatureTable.ROWS[&""]["tempo"]["jagd_nacht"]   ## Spieler geht 5 m/s: man kann weglaufen
const SPEED_CHASE_DAY := CreatureTable.ROWS[&""]["tempo"]["jagd_tag"]
const ATTACK_R := CreatureTable.ROWS[&""]["angriff"]["reichweite"]
const ATTACK_CD := CreatureTable.ROWS[&""]["angriff"]["pause"]
const STUN_S := 0.6
## T100: Angriff in drei Phasen: Ausholen (Vorwarnung, Modell lehnt sich zurueck), Zuschlagen (der Treffer faellt am Ende des Ausholens, Modell
## schnellt nach vorn und streckt sich), Erholen. Ein Treffer des Spielers (Stun) oder Licht bricht den Angriff ab.
const WINDUP_S := 0.5
const STRIKE_S := 0.12
const RECOVER_S := 0.25
const LEAN_BACK := 0.75          ## Neigung (rad) am Ende des Ausholens (Kopf nach hinten); T163: 0,5 -> 0,75
const WIND_RISE := 0.08          ## T163: Streckung nach oben am Umkehrpunkt des Ausholens
const WIND_PEAK := 0.7           ## T163: voller Ausschlag nach diesem Anteil der Ausholzeit, danach Innehalten bis zum Schlag (Zeiten unveraendert)
const LEAN_FWD := 0.75           ## Neigung (rad) am Ende des Zuschlagens (nach vorn)
const STRETCH := 0.14            ## Streckung (Anteil der Hoehe) beim Zuschlagen
const STRIKE_REACH := 1.3        ## Treffer gilt, wenn der Spieler im Moment des Schlags hoechstens ATTACK_R * das entfernt ist
const KNOCKBACK := 1.5
const LIGHT_R := 5.4             ## Lichtradius (m) einer Fackel; Kerzen kleiner (aus der Lampenreichweite)
const REACH := 2.6               ## Spieler-Hieb: Reichweite
const REACH_COS := 0.80          ## Spieler-Hieb: halber Winkel (cos 37 Grad)
const RESPAWN_S := 300.0
const BODY_R := 0.45
## T150: Steinlaeufer (zweite Art, `kind` = &"runner"): lebt am Felshang, springt an. Alle Zahlen stehen auch im Hub (creature_sim.py).
const R_HP := CreatureTable.ROWS[&"runner"]["leben"]
const R_SPEED_DAY := CreatureTable.ROWS[&"runner"]["tempo"]["jagd_tag"]          ## Verfolgung tags
const R_SPEED_NIGHT := CreatureTable.ROWS[&"runner"]["tempo"]["jagd_nacht"]        ## ... nachts
const R_SIGHT_DAY := CreatureTable.ROWS[&"runner"]["sicht"]["tag"]
const R_SIGHT_NIGHT := CreatureTable.ROWS[&"runner"]["sicht"]["nacht"]
const R_REVIER := CreatureTable.ROWS[&"runner"]["revier"]
const R_WINDUP_S := 0.4           ## Ducken vor dem Sprung (Ziel steht erst an dessen Ende fest)
const R_JUMP_S := 0.5             ## Sprungdauer
const R_JUMP_DIST := 3.5          ## Sprungweite
const R_JUMP_FROM := 4.0          ## springt aus hoechstens so viel Abstand an; landet nach min(Abstand, R_JUMP_DIST)
const R_JUMP_ARC := 1.1           ## Scheitelhoehe des Sprungs (nur Anzeige)
const R_HIT_R := CreatureTable.ROWS[&"runner"]["angriff"]["reichweite"]              ## Treffer, wenn der Spieler bei der Landung hoechstens so weit vom Landepunkt steht
const R_DAMAGE := CreatureTable.ROWS[&"runner"]["angriff"]["schaden"]
const R_RECOVER_S := 1.2          ## Erholung nach der Landung: verwundbar, weicht nicht aus
const R_CD := CreatureTable.ROWS[&"runner"]["angriff"]["pause"]
const R_DODGE := CreatureTable.ROWS[&"runner"]["ausweichen_nahkampf"]              ## Wahrscheinlichkeit, einem Hieb auszuweichen (ausser in Erholung/Benommenheit)
const R_LOSE_S := 8.0             ## auf ebenem Boden verliert er den Spieler nach so vielen Sekunden
const R_FLAT_DEG := 8.0
const R_HABITAT_DEG := 20.0
const R_HOME_MIN := 100.0         ## mindestens so weit vom Start
const R_BAND_LO := 400.0
const R_BAND_HI := 700.0
## T151: Ruinenwaechter (`kind` = &"guard"): zwei je Ruine mit Fundstueck (ausser der Tutorial-Ruine), stehen reglos, bis das Fundstueck genommen ist.
## Gleiche Zahlen im Hub (creature_sim.py).
const G_HP := CreatureTable.ROWS[&"guard"]["leben"]
const G_SPEED := CreatureTable.ROWS[&"guard"]["tempo"]["jagd_tag"]
const G_AGGRO_R := CreatureTable.ROWS[&"guard"]["revier"]           ## Umkreis um die Ruine, in dem er verfolgt
const G_LEAVE_S := 20.0           ## so lange alle Spieler ausserhalb -> zurueck an den Posten, reglos
const G_HIT_R := CreatureTable.ROWS[&"guard"]["angriff"]["reichweite"]              ## Schlagkegel: Reichweite
const G_CONE_DEG := 45.0          ## Schlagkegel: halber Winkel
const G_DAMAGE := CreatureTable.ROWS[&"guard"]["angriff"]["schaden"]
const G_PERIOD := CreatureTable.ROWS[&"guard"]["angriff"]["pause"]             ## Takt je Waechter (Beginn zu Beginn)
const G_WINDUP_S := 0.9
const G_GAP := 1.2                ## zwei Waechter derselben Ruine beginnen ihre Schlaege mindestens so weit auseinander (kein Doppelangriff)
const G_POST := 2.5               ## Posten: so weit links/rechts vom Sockel
## T201: an der Reviergrenze nicht stehen bleiben. Steht der jagende Waechter hoechstens G_EDGE innerhalb von G_AGGRO_R und ist kein Spieler im Revier,
## zieht er sich sofort zurueck: G_RETREAT_S lang mit G_RETREAT_X-fachem Tempo zum Posten, in der Zeit prallt jeder Treffer ab ("Der Waechter zieht sich
## zurueck"; keine Lebenspunkte weg, keine Heilung). T254: Danach (und ueberall sonst im Revier, sobald kein Spieler mehr darin ist) geht er sofort heim
## (return, G_RETREAT_X-faches Tempo, "leash_home") und steht am Posten wieder reglos (idle) - kein Stehenbleiben an der Grenze mehr.
const G_EDGE := 1.5
const G_RETREAT_S := 2.0
const G_RETREAT_X := 1.5
const RETREAT_MSG := "Der Waechter zieht sich zurueck"
## T224: Ein Treffer (Pfeil) macht jede Kreatur feindlich gegen den Schuetzen, auch ausserhalb von Sicht und Revier ("Reiz", cr.prov). Sie laeuft
## (Verfolgungstempo, um Module herum) zur letzten bekannten Stelle des Schuetzen (Ort beim Schuss). Sieht sie ihn unterwegs nach den ueblichen Regeln,
## verfolgt sie normal. Am Ziel (PROV_REACHED) oder ohne Weg (PROV_BLOCK_S festgelaufen, geschlossenes Haus) sucht sie PROV_SEARCH_S lang und gibt dann
## auf; am Revierrand gibt sie sofort auf (Leine: Waechter wie T201, die anderen kehren heim). Ein weiterer Treffer setzt Ziel und Suche neu.
## Gleiche Zahlen im Hub (creature_sim.py).
const PROV_SEARCH_S := 8.0
const PROV_REACHED := 2.0
const PROV_BLOCK_S := 1.0
const PROV_LEASH := 0.5           ## so nah am Revierrand gilt die Leine als erreicht
const PROV_LOOK := 1.5            ## rad/s: dreht sich beim Suchen um
## T311: Anlauf im Bogen und Pause nach dem Schlag. Gleiche Zahlen und Formeln im Hub (creature_sim.py); Seite und Dauer aus arc_h01 (Index, Zaehler),
## in GDScript und Python dieselbe Ganzzahl-Rechnung, kein Zufallsgenerator.
const ARC_DEG := 25.0             ## seitlicher Versatz beim Verfolgen ...
const ARC_NEAR := 5.0             ## ... unter ARC_NEAR m 0, ab ARC_FULL m voll, dazwischen linear
const ARC_FULL := 7.0
const ARC_SWITCH_MIN := 3.0       ## Seite wechselt alle 3..5 s
const ARC_SWITCH_MAX := 5.0
const PAUSE_MIN := 0.6            ## nach jedem Schlag so lange Abstand halten und umkreisen (Radius Reichweite + PAUSE_RING)
const PAUSE_MAX := 1.2
const PAUSE_RING := 1.0
const FEINT_R := 4.0              ## Wolf und Steinlaeufer: einmal je Begegnung bei 4 m 0,4 s stehen (Antaeuschen)
const FEINT_S := 0.4
## T312: Suchen an der letzten Sichtung, Rueckzug bei wenig Leben (gleiche Zahlen im Hub). Verliert eine jagende Kreatur den Spieler, laeuft sie zur
## letzten Sichtung (ins Revier geholt, SEEK_IN m vor dem Rand) und sucht dort PROV_SEARCH_S lang (Weg und Suche wie T224). Unter FLEE_FRAC der Leben
## flieht sie FLEE_S lang vom Spieler weg (Jagdtempo), geht heim und heilt REGEN_HP je REGEN_S bis voll. Waechter und Riese fliehen nicht.
const SEEK_IN := 1.5
const FLEE_FRAC := 0.25
const FLEE_S := 8.0
const REGEN_S := 10.0
const REGEN_HP := 1.0
const FLEE_KINDS := [&"", &"runner", &"wolf", &"frostwolf", &"alpha"]
const SEEK_KINDS := [&"", &"runner", &"wolf", &"giant", &"frostwolf", &"alpha"]
## T313: Gruppen. Jagende Kreaturen derselben Art im Umkreis PACK_R um den Spieler bilden eine Gruppe (Waechter haben ihre eigene, T151; der Riese ist
## allein). Einer greift an, bis zu PACK_ACTIVE - 1 umkreisen ihn im Abstand Reichweite + FLANK_RING auf gleich verteilten Plaetzen (2: 180, 3: je 120
## Grad), weitere warten weiter aussen (+ WAIT_RING) ohne Angriff. Die Angreiferrolle wechselt alle PACK_SWITCH_MIN..MAX s auf den Naechsten der anderen,
## sofort, wenn der Angreifer getroffen wird oder aus der Gruppe faellt. Gleiche Formel wie creature_sim.py (Hub).
const PACK_R := 20.0
const PACK_ACTIVE := 3
const FLANK_RING := 2.0
const WAIT_RING := 4.0
const PACK_SWITCH_MIN := 4.0
const PACK_SWITCH_MAX := 6.0
const PACK_KINDS := [&"", &"runner", &"wolf", &"crab", &"frostwolf", &"alpha"]
## T331: Frostwolf-Rudel (gleiche Zahlen wie procworld-server/creature_sim.py). Ablauf des Schattenwolfs, aber auch tags wach. Der Leitwolf ruft beim
## Entdecken alle Rudelmitglieder im Umkreis HOWL_R; faellt er, fliehen die uebrigen PACK_FLEE_S lang.
const FROST_KINDS := [&"frostwolf", &"alpha"]
const HOWL_R := 60.0
const HOWL_LOSE := 85.0          ## Gerufene verfolgen so weit: HOWL_R plus Sicht des Leitwolfs (22 m) und etwas Luft
const PACK_FLEE_S := 10.0
const ALPHA_SCALE := 1.25
const HOWL_MSG := "Ein Leitwolf heult - das Rudel kommt!"
signal howled(i: int)
signal glowed(i: int)               ## T334: Glutgeist glueht auf (Meldung)
signal screeched(i: int)             ## T333: Adler setzt zum Sturz an (Meldung)
## T332: Sumpfechse (gleiche Zahlen wie procworld-server/creature_sim.py). "Ufer" ist der Rand zum Wasser; die Uferkarte (SHORE_N x SHORE_N Zellen a 1 m um die
## Heimat, je Zelle der Abstand zum Wasser in halben Metern als Zeichen ab "0", im Wasser 0) geht an den Hub, damit beide dieselbe Regel rechnen.
const LZ_SPEED := 1.0
const LZ_WATER_SPEED := 4.0
const LZ_REACH := 2.0
const LZ_SIGHT := 10.0
const LZ_LOSE := 16.0
const LZ_SHORE_ATTACK := 4.0      ## Spieler so nah am Ufer (oder im Wasser) werden angegriffen
const LZ_CHASE_LAND := 6.0        ## so weit vom Wasser geht sie an Land
const LZ_WINDUP_S := 0.5          ## Maul auf
const LZ_CD := 1.5
const LZ_GIVEUP_S := 3.0
const LZ_H := 0.5                 ## Hoehe des Modells; schwimmend ragt davon LZ_H * (1 - LZ_SWIM) heraus
const LZ_SWIM := 0.62
const LZ_DEPTH_LO := 0.4
const LZ_DEPTH_HI := 1.5
const SHORE_N := 41
const SHORE_PAD := 8
## T333: Klippenadler (gleiche Zahlen wie procworld-server/creature_sim.py). "alt" ist die Hoehe ueber dem Grund. Kreist EA_ORBIT m um seine Klippe in
## EA_MID +- EA_SWING m; Sturz auf Spieler im Umkreis EA_SIGHT: EA_WARN_S Schrei (Fluegel angelegt), Sturz mit EA_DIVE m/s, danach EA_GROUND_S am Boden.
const EA_SPEED := 9.0
const EA_DIVE := 22.0             ## schneller als der Drachen (hoechstens 15 m/s)
const EA_ORBIT := 12.0
const EA_MID := 32.0
const EA_SWING := 4.0
const EA_FLAT := 4.0              ## Gelaende unter der Kreisbahn schwankt hoechstens so viel (dann bleibt er 25-40 m ueber Grund)
const EA_LOW := 25.0
const EA_SIGHT := 30.0
const EA_ABORT := 45.0
const EA_WARN_S := 1.0
const EA_GROUND_S := 1.5
const EA_CD := 8.0
const EA_HIT := 1.5               ## so nah (3D) zaehlt der Sturz
const EA_GLIDE_S := 3.0           ## getroffener Gleitflieger: Sinkrate x2 so lange
const SCREECH_MSG := "Ein Klippenadler schreit - Sturzflug!"
## T334: Glutgeist (gleiche Zahlen wie procworld-server/creature_sim.py). Schwebt EM_HOVER m ueber Grund, naeht sich bis EM_STOP, glueht EM_WINDUP_S auf und
## stoesst Feuer aus: alle im Umkreis EM_BURST_R, die nicht mindestens EM_WET tief im Wasser sind, verlieren 2 Herzen (das Schild hilft nicht). Im Regen
## erlischt er nach EM_RAIN_S.
const EM_SPEED := 2.0
const EM_HOVER := 0.5
const EM_SIGHT := 12.0
const EM_LOSE := 22.0
const EM_REVIER := 30.0
const EM_STOP := 3.0
const EM_BURST_R := 4.0
const EM_WINDUP_S := 1.2
const EM_CD := 3.0
const EM_WET := 0.6
const EM_RAIN_S := 20.0
const EM_RAIN_MIN := 0.2          ## ab dieser Regenstaerke regnet es
const EM_LIGHT_R := 6.0
const EM_FLASH_S := 0.5           ## so lange steht die Feuerflaeche
const EM_HOT_MSG := "Ein Glutgeist glueht auf - ins Wasser oder weg!"
var raining := false              ## T334: von world.gd gesetzt (Wetter)
var _em_lights: Array[OmniLight3D] = []
var _em_fx: Array = []            ## [{node, t}]
## T330: Krabbenpanzer (gleiche Zahlen wie procworld-server/creature_sim.py). Treffer aus dem vorderen Kegel (halber Winkel CRAB_ARMOR_DEG) machen nichts,
## von hinten (ebenso breiter Kegel) das Doppelte. Der Koerper dreht sich in jedem Zustand hoechstens CRAB_TURN; die Zange greift nur nach vorn (CRAB_GRIP_DEG).
const CRAB_TURN := PI / 2.0
const CRAB_ARMOR_DEG := 45.0
const CRAB_BACK_X := 2
const CRAB_GRIP_DEG := 90.0
const CRAB_BEACH_LO := 0.5
const CRAB_SAND_H := 2.4            ## Heimat auf Sand (mittlere Sandgrenze im Gelaende-Shader)
const CRAB_BEACH_H := 3.0           ## weiter ueber dem Wasser geht sie nicht
const CRAB_FLAT_DEG := 15.0
const CRAB_GROUP_GAP := 60.0
const ARMOR_MSG := "Der Panzer haelt - von hinten treffen"
const PACK_ANCHOR_RATE := 90.0   ## Grad/s, die der Platzanker dem Angreifer folgt
const FLANK_X := 1.75            ## Flankierer laufen ihren Platz schneller an als die Jagd (sie greifen nicht an)
const G_SCALE := 1.3
const GRID_NG := 41               ## Hub-Raster der Waechter: 41 x 41 Zellen a 2 m (der 40-m-Umkreis muss begehbar sein)
## T153: Schattenwolf (`kind` = &"wolf"): nur nachts (tags verborgen: nicht zu sehen, nicht zu treffen, kein Aggro). Verliert die Spur, wenn der Spieler
## in mindestens W_DEEP m tiefes Wasser geraet (nach W_SCENT_S, die Frist laeuft auch weiter, wenn er wieder heraus ist).
const W_HP := CreatureTable.ROWS[&"wolf"]["leben"]
const W_SPEED := CreatureTable.ROWS[&"wolf"]["tempo"]["jagd_tag"]              ## Jagdtempo
const W_WALK := CreatureTable.ROWS[&"wolf"]["tempo"]["streifen_tag"]
const W_SIGHT := CreatureTable.ROWS[&"wolf"]["sicht"]["nacht"]             ## nachts: Aggro ab hier
const W_LOSE := CreatureTable.ROWS[&"wolf"]["verlust"]
const W_REVIER := CreatureTable.ROWS[&"wolf"]["revier"]
const W_BITE_R := CreatureTable.ROWS[&"wolf"]["angriff"]["reichweite"]             ## Biss: Kegel-Reichweite
const W_BITE_DEG := 45.0          ## Biss: halber Winkel
const W_DAMAGE := CreatureTable.ROWS[&"wolf"]["angriff"]["schaden"]
const W_WINDUP_S := 0.35
const W_CD := CreatureTable.ROWS[&"wolf"]["angriff"]["pause"]
const W_DEEP := 1.5               ## Wassertiefe, die die Spur verwischt
const W_SCENT_S := 3.0
## T153: Bergriese (`kind` = &"giant"): wittert auf GI_SCENT, Vorwarnung GI_WARN_S (Arme hoch, roter Ring), dann Flaechenschlag GI_SLAM_R auf ALLE
## (das Schild hilft nicht). Meidet nichts: geht durch Wasser, scheut kein Licht.
const GI_HP := CreatureTable.ROWS[&"giant"]["leben"]
const GI_SPEED := CreatureTable.ROWS[&"giant"]["tempo"]["jagd_tag"]
const GI_SCENT := CreatureTable.ROWS[&"giant"]["sicht"]["tag"]
const GI_LOSE := CreatureTable.ROWS[&"giant"]["verlust"]
const GI_REVIER := CreatureTable.ROWS[&"giant"]["revier"]
const GI_TRIGGER := 4.0           ## so nah, dann holt er aus
const GI_SLAM_R := CreatureTable.ROWS[&"giant"]["angriff"]["reichweite"]
const GI_DAMAGE := CreatureTable.ROWS[&"giant"]["angriff"]["schaden"]
const GI_WARN_S := 1.5
const GI_RECOVER_S := 0.8
const GI_CD := CreatureTable.ROWS[&"giant"]["angriff"]["pause"]                ## Pause nach dem Schlag
const GI_SCALE := 2.4
## T161: Ausweichen vor Pfeilen je Art (Chance je Pfeil, ein Seitwaertsschritt DODGE_STEP m). Nur, wer den Schuetzen sieht (wach, nicht verborgen, nicht
## benommen, Steinlaeufer nicht in der Erholung, Schuetze in Sichtweite DODGE_SEE oder schon in Verfolgung). Der Riese weicht nicht aus, er wirft.
const ARROW_DODGE := {&"": CreatureTable.ROWS[&""]["ausweichen"], &"runner": CreatureTable.ROWS[&"runner"]["ausweichen"], &"guard": CreatureTable.ROWS[&"guard"]["ausweichen"], &"wolf": CreatureTable.ROWS[&"wolf"]["ausweichen"], &"giant": CreatureTable.ROWS[&"giant"]["ausweichen"], &"crab": CreatureTable.ROWS[&"crab"]["ausweichen"], &"frostwolf": CreatureTable.ROWS[&"frostwolf"]["ausweichen"], &"alpha": CreatureTable.ROWS[&"alpha"]["ausweichen"], &"lizard": CreatureTable.ROWS[&"lizard"]["ausweichen"], &"eagle": CreatureTable.ROWS[&"eagle"]["ausweichen"], &"ember": CreatureTable.ROWS[&"ember"]["ausweichen"], &"dragon": CreatureTable.ROWS[&"dragon"]["ausweichen"]}
const DODGE_SEE := {&"": CreatureTable.ROWS[&""]["ausweich_sicht"], &"runner": CreatureTable.ROWS[&"runner"]["ausweich_sicht"], &"guard": CreatureTable.ROWS[&"guard"]["ausweich_sicht"], &"wolf": CreatureTable.ROWS[&"wolf"]["ausweich_sicht"], &"giant": CreatureTable.ROWS[&"giant"]["ausweich_sicht"], &"crab": CreatureTable.ROWS[&"crab"]["ausweich_sicht"], &"frostwolf": CreatureTable.ROWS[&"frostwolf"]["ausweich_sicht"], &"alpha": CreatureTable.ROWS[&"alpha"]["ausweich_sicht"], &"lizard": CreatureTable.ROWS[&"lizard"]["ausweich_sicht"], &"eagle": CreatureTable.ROWS[&"eagle"]["ausweich_sicht"], &"ember": CreatureTable.ROWS[&"ember"]["ausweich_sicht"], &"dragon": CreatureTable.ROWS[&"dragon"]["ausweich_sicht"]}
const DODGE_STEP := 0.8
## T161: Felswurf des Riesen: aus mehr als TH_MIN m getroffen (bis TH_MAX) -> Ring (TH_R) am Ort des Schuetzen, TH_WARN_S Vorwarnung bis zum Einschlag,
## TH_DAMAGE Herzen (8 Viertel) auf alle naeher als TH_R. Der Fels fliegt die letzten TH_FLY_S * Abstand / TH_MAX Sekunden. Hoechstens ein Wurf je TH_CD s.
const TH_MIN := 12.0
const TH_MAX := 30.0
const TH_R := 2.5
const TH_WARN_S := 1.2
const TH_FLY_S := 0.9
const TH_DAMAGE := 2
const TH_CD := 4.0
## T165: Todeseffekt (reine Anzeige): FX_N Wuerfel (FX_MIN..FX_MAX m) in der Koerperfarbe der Variante driften FX_S s nach aussen/oben, schrumpfen und
## blenden aus; darunter ein dunkler Bodenschatten, der ab dem Tod in FX_SHADOW_S s verblasst. Danach bleibt nichts liegen.
const FX_N := 24
const FX_MIN := 0.08
const FX_MAX := 0.16
const FX_S := 0.8
const FX_SHADOW_S := 1.5
const BODY_COLOR := {&"": CreatureTable.ROWS[&""]["farbe"], &"runner": CreatureTable.ROWS[&"runner"]["farbe"], &"guard": CreatureTable.ROWS[&"guard"]["farbe"], &"wolf": CreatureTable.ROWS[&"wolf"]["farbe"], &"giant": CreatureTable.ROWS[&"giant"]["farbe"], &"crab": CreatureTable.ROWS[&"crab"]["farbe"], &"frostwolf": CreatureTable.ROWS[&"frostwolf"]["farbe"], &"alpha": CreatureTable.ROWS[&"alpha"]["farbe"], &"lizard": CreatureTable.ROWS[&"lizard"]["farbe"], &"eagle": CreatureTable.ROWS[&"eagle"]["farbe"], &"ember": CreatureTable.ROWS[&"ember"]["farbe"], &"dragon": CreatureTable.ROWS[&"dragon"]["farbe"]}
const BODY_H := {&"": CreatureTable.ROWS[&""]["groesse"], &"runner": CreatureTable.ROWS[&"runner"]["groesse"], &"guard": CreatureTable.ROWS[&"guard"]["groesse"], &"wolf": CreatureTable.ROWS[&"wolf"]["groesse"], &"giant": CreatureTable.ROWS[&"giant"]["groesse"], &"crab": CreatureTable.ROWS[&"crab"]["groesse"], &"frostwolf": CreatureTable.ROWS[&"frostwolf"]["groesse"], &"alpha": CreatureTable.ROWS[&"alpha"]["groesse"], &"lizard": CreatureTable.ROWS[&"lizard"]["groesse"], &"eagle": CreatureTable.ROWS[&"eagle"]["groesse"], &"ember": CreatureTable.ROWS[&"ember"]["groesse"], &"dragon": CreatureTable.ROWS[&"dragon"]["groesse"]}
## T166: Raeucherwerk haelt Nachtkreaturen (nur Art "") INCENSE_S s lang in INCENSE_R m fern - wie Licht: sie weichen aus und greifen dort niemanden an.
const INCENSE_R := 12.0
const INCENSE_S := 60.0
var incense: Array[Dictionary] = []   ## {pos, until (Simulationsuhr)}
## Pruefstand: Ausweichchance fuer alle Arten erzwingen (-1 = Tabelle, 0 = aus).
static var test_dodge := -1.0
## T153-Entscheid: Ringe nach Weltgroesse. Ab BAND_METERS_FROM m fernstem Land gelten die Meter aus dem Katalog (Wolf 1100..1800, Riese > 1800),
## sonst Anteile der Landflaeche nach Entfernung: Wolf 67..90 %, Riese die fernsten 10 %.
const BAND_METERS_FROM := 1900.0
## T154: vier Farbvarianten je Gegnertyp (gleiche Geometrie): Faktor auf Leben und Schaden. A blass/gruenlich, B normal, C dunkel/rot, D fast schwarz
## mit gluehenden Augen. Schaden bleibt in ganzen Herzen: Grundschaden x Faktor, gerundet, mindestens 1.
const VARIANTS := [
	{"name": "A", "hp": 0.7, "dmg": 0.7},
	{"name": "B", "hp": 1.0, "dmg": 1.0},
	{"name": "C", "hp": 1.4, "dmg": 1.3},
	{"name": "D", "hp": 2.0, "dmg": 1.6},
]
## Verteilung nach Entfernung zum Start (Gewichte A, B, C, D): nah (< VAR_NEAR m) nur A und B, mittig dazu C, D nur im aeussersten Ring (Riesenring, T153) und selten.
const VAR_NEAR := 400.0
const VAR_WEIGHTS := {&"near": [45, 55, 0, 0], &"mid": [20, 45, 35, 0], &"outer": [10, 35, 35, 20]}
const SHIELD_HALF_DEG := 15.0    ## T149: das Schild blockt nur den Kegel von vorn (halber Winkel)
const NIGHT_ACTIVE := 0.5        ## ab dieser Dunkelheit (0..1) gilt "Nacht"

var terrain: HeightField
var isle: StringName = &"heimat"   ## T306: Inseltyp des Segments (praegt alle Gegner hier, IslandEnemies)
var poison_t := -1.0   ## T306: Tropen-Gift - Sekunden bis zum Extra-Viertel (< 0: keins unterwegs)
var ember_t := -1.0    ## T306: Vulkan-Glut - Sekunden bis zum Extra-Viertel
var vegetation: Vegetation
var builder: Builder
var ruins: Ruins
var vitals: Vitals
var player: Node3D
var hand: HandTool               ## fuer die Fackel in der Hand (Lichtquelle)
var shield_up := false           ## T149: Schild des Spielers oben (setzt die Welt je Bild)
var fire_shield := false   ## T325: Feuerschild eingesetzt (blockt Feuer im Kegel)
var frost_cover := false   ## T325: Frostfellbezug (kein Frost- und Giftbiss)
var ember_blade := false   ## T325: Glutklinge in der Hand
var shield_half := SHIELD_HALF_DEG   ## T239: Stufe des Schilds (setzt die Welt)
var player_yaw := 0.0
var night := 0.0                 ## Dunkelheit 0 (Tag) .. 1 (Nacht), von der Welt gesetzt
## Je Kreatur: {home: Vector3, pos: Vector3, yaw, state (&"rest"/&"patrol"/&"chase"/&"stun"/&"dead"), t (Restzeit), cd (Angriffspause), hp, rng, respawn, moved (Bewegung gesamt), hit_by_light}
var list: Array[Dictionary] = []
var _mi: MultiMeshInstance3D
var _mr: MultiMeshInstance3D     ## T150: Steinlaeufer (eigenes Netz)
var _mg: MultiMeshInstance3D     ## T151: Ruinenwaechter (eigenes Netz)
## T151: geteilter Zustand je Ruine: site -> {awake, aggro, away, next_atk, gx, gz}. `clock` = Simulationszeit (fuer den Abstand zweier Schlaege).
var guard_groups := {}
var clock := 0.0
signal attack_started(i: int)                ## T100: Ausholen beginnt
signal attack_struck(i: int, hit: bool)      ## T100: Schlag; hit = Spieler getroffen (Herz abgezogen)
signal dodged(i: int)                        ## T150: Steinlaeufer ist einem Hieb ausgewichen (T161: auch Pfeilen, alle Arten)
signal deflected(i: int)                     ## T201: Treffer prallt am zurueckziehenden Waechter ab
signal rock_landed(i: int, pos: Vector3, hit: bool)   ## T161: Felswurf des Riesen schlaegt ein
signal hit_landed(i: int, killed: bool, pos: Vector3)   ## T61: Treffer (fuer Klang)

## T133: Hub-Betrieb. Ist der Hub verbunden und fuehrt die Kreaturen (hub_mode), laeuft die KI im Hub (revierweise, 10 Hz); der Client zeigt nur an: er gleitet
## zu den gemeldeten Stellen (HUB_SPEED m/s hoechstens), setzt die Hoehe aus dem Gelaende und spielt die Angriffsanimation nach. Zuhauen wird beim Hub angefragt.
signal roster_lost(info: String)   ## T242: Hub-Eintrag ohne lokales Gegenstueck - die Welt schickt die Liste erneut (Neuaufbau der Zuordnung)
signal strike_request(i: int, damage: int)
const HUB_SPEED := 6.0
var hub_mode := false
var _dmg_ts := {}           ## i -> Zeit (ms) der letzten cdamage-Meldung (kann dem Zustandsstrom um einen Takt vorauslaufen)
var _strike_pending := {}   ## i -> Sekunden seit Beginn des Schlags ohne cdamage (dann "daneben")
var _bars: Array[MeshInstance3D] = []
var _ppos := Vector3(INF, 0, INF)   ## Spielerposition des letzten advance (fuer die Lebensanzeige nach einem Treffer)
var packs := {}          ## T313: Art -> {atk: Index, next: Uhr, n: Wechsel, th: Anker, th_atk, hit}
var role_log: Array = []  ## T313: [Uhr, Art, Index des neuen Angreifers, Grund neu|zeit|treffer|weg]
var _pack_dt := 0.0
var _ppos_prev := Vector3(INF, 0, INF)   ## T312: Spielerposition des vorigen advance (dort sah eine jagende Kreatur ihn zuletzt)
var _sources: Array = []         ## Lichtquellen des letzten Bildes: [{pos: Vector3, r: float}]

func setup(field: HeightField, veg: Vegetation = null, bld: Builder = null, ru: Ruins = null, vit: Vitals = null) -> void:
	terrain = field
	isle = field.config.island_type if field != null and field.config != null else &"heimat"   # T306
	vegetation = veg
	builder = bld
	ruins = ru
	vitals = vit

## Pro Ruine (ausser der Tutorial-Ruine) eine Kreatur. Gibt die Zahl zurueck.
## T549: Plaetze, die alle anderen Arten des Inseltyps noch brauchen (Laeufer, Waechter, Wolf, Riese, eigene Arten, Drache). `from`: nur die Arten, die
## nach dieser an die Reihe kommen (&"" = alle). Krabbengruppen zaehlen mit CRAB_MIN Tieren, Frostrudel mit 5.
const SPAWN_ORDER := ["runner", "guard", "wolf", "giant", "crab", "frost", "lizard", "eagle", "ember", "dragon"]
const CRAB_MIN := 2
func reserved(from: String = "") -> int:
	var c := IslandEnemies.counts(isle)
	var need := {"runner": roundi(4 * float(c["runner"])), "guard": guard_sites().size() * 2, "wolf": c["wolf"], "giant": c["giant"], "crab": int(c.get("crab", 0)) * CRAB_MIN,
		"frost": int(c.get("frost", 0)) * 5, "lizard": c.get("lizard", 0), "eagle": c.get("eagle", 0), "ember": c.get("ember", 0),
		"dragon": int(isle == &"vulkan" and terrain != null and terrain.has_crater())}
	var n := 0
	for k: String in SPAWN_ORDER.slice(SPAWN_ORDER.find(from) + 1):
		n += int(need[k])
	return n

## T549: Nachtkreaturen je Ruine. Sie fuellen, was die anderen Arten von SEG_MAX_CREATURES uebrig lassen (gleichmaessig ueber die Ruinen), hoechstens die Zahl
## der Tabelle und nie weniger als vor der Verdopplung.
func night_factor() -> float:
	var f: float = IslandEnemies.counts(isle)["night"]
	if ruins == null:
		return f
	var n := ruins.sites.filter(func(s): return not s.get("tutorial", false)).size()
	if n == 0:
		return f
	var room := SEG_MAX_CREATURES - reserved()
	return clampf(float(room) / n, f * 0.5, f)

func generate(seed_v: int) -> int:
	list.clear()
	var f_night: float = night_factor()   # T306: je Inseltyp, T549: soweit unter SEG_MAX_CREATURES Platz ist
	var k_site := 0
	if ruins != null:
		for i in ruins.sites.size():
			var site: Dictionary = ruins.sites[i]
			if site.get("tutorial", false):
				continue
			var n_here := floori((k_site + 1) * f_night + 1e-6) - floori(k_site * f_night + 1e-6)
			k_site += 1
			for n in n_here:
				var home: Vector3 = site["pos"]
				var rng := RandomNumberGenerator.new()
				rng.seed = hash([seed_v, i, 60]) if n == 0 else hash([seed_v, i, 60, n])
				var a := rng.randf() * TAU
				var p := home + Vector3(cos(a) * 5.0, 0, sin(a) * 5.0)
				p.y = terrain.height_at(p.x, p.z)
				if n > 0:
					home = p   # T549: jede hat ihre eigene Heimat - der Hub erkennt Tiere an Art und Heimat, zwei gleiche verwechselte er
				list.append({"home": home, "pos": p, "yaw": a, "state": &"rest", "t": 2.0, "cd": 0.0, "hp": HP, "rng": rng, "respawn": 0.0, "moved": 0.0, "flash": 0.0, "kb": 0.0, "atk": &"", "at": 0.0})
	_rebuild()
	return list.size()

## T425: eine Kreatur der Art `kind` (Zeile in CreatureTable, auch zur Laufzeit per add_row) an `pos` setzen. Ohne Code je Art: Leben, Tempo, Sicht, Angriff
## stammen aus der Zeile. Gibt den Index zurueck.
func spawn_kind(kind: StringName, pos: Vector3, seed_v: int = 425) -> int:
	var r2 := RandomNumberGenerator.new()
	r2.seed = hash([seed_v, 425, str(kind), list.size()])
	var p := pos
	p.y = terrain.height_at(p.x, p.z)
	var d := {"home": p, "pos": p, "yaw": r2.randf() * TAU, "state": &"rest", "t": 2.0, "cd": 0.0, "rng": r2, "respawn": 0.0, "moved": 0.0, "flash": 0.0, "kb": 0.0, "atk": &"", "at": 0.0}
	if kind != &"":
		d["kind"] = kind
	d["hp"] = max_hp(d)
	list.append(d)
	_rebuild()
	return list.size() - 1

static func kind_of(cr: Dictionary) -> StringName:
	return cr.get("kind", &"")

static func is_runner(cr: Dictionary) -> bool:
	return cr.get("kind", &"") == &"runner"

static func is_guard(cr: Dictionary) -> bool:
	return cr.get("kind", &"") == &"guard"

## Wolfsartig (Ablauf, Netz, Raster): Schattenwolf, Frostwolf, Leitwolf.
static func is_wolf(cr: Dictionary) -> bool:
	var k: StringName = cr.get("kind", &"")
	return k == &"wolf" or k in FROST_KINDS

## Nur der Schattenwolf ist tags verborgen (T331: Frostwoelfe jagen auch am Tag).
static func is_night_wolf(cr: Dictionary) -> bool:
	return cr.get("kind", &"") == &"wolf"

static func is_lizard(cr: Dictionary) -> bool:
	return cr.get("kind", &"") == &"lizard"

static func is_ember(cr: Dictionary) -> bool:
	return cr.get("kind", &"") == &"ember"

static func is_eagle(cr: Dictionary) -> bool:
	return cr.get("kind", &"") == &"eagle"

static func is_frost(cr: Dictionary) -> bool:
	return cr.get("kind", &"") in FROST_KINDS

## T330/T331: Arten mit eigenem Vorkommen - sie zaehlen nicht zum Bestand, aus dem die Zusaetze (T358) entstehen.
static func is_own_spawn(cr: Dictionary) -> bool:
	return is_crab(cr) or is_frost(cr) or is_lizard(cr) or is_eagle(cr) or is_ember(cr)

## T313/T331: Gruppenschluessel - der Leitwolf gehoert zur Gruppe seiner Woelfe.
static func pack_kind(cr: Dictionary) -> StringName:
	var k := kind_of(cr)
	return &"frostwolf" if k == &"alpha" else k

static func is_giant(cr: Dictionary) -> bool:
	return cr.get("kind", &"") == &"giant"

static func is_crab(cr: Dictionary) -> bool:
	return cr.get("kind", &"") == &"crab"

## T330: Winkel (Grad) zwischen der Blickrichtung der Kreatur und der Richtung zum Punkt `at`.
static func face_angle(cr: Dictionary, at: Vector3, face: float = INF) -> float:
	var pos: Vector3 = cr["pos"]
	var d := Vector2(at.x - pos.x, at.z - pos.z)
	if d.length() < 0.001:
		return 0.0
	var yaw: float = cr["yaw"] if face == INF else face
	return rad_to_deg(absf(angle_difference(yaw, d.angle())))

## T330: Schaden gegen den Panzer: 0 im vorderen Kegel, doppelt im hinteren, sonst wie er ist. Fuer andere Arten unveraendert.
static func armored_damage(cr: Dictionary, damage: float, from: Vector3) -> float:
	if not CreatureTable.marker(kind_of(cr), "panzer_vorn") or not is_finite(from.x):
		return damage
	var a := face_angle(cr, from)
	if a <= CRAB_ARMOR_DEG + 1e-4:
		return 0.0
	if a >= 180.0 - CRAB_ARMOR_DEG - 1e-4:
		return damage * CRAB_BACK_X
	return damage

## Meldung zum abgeprallten Treffer an Kreatur i.
func deflect_msg(i: int) -> String:
	return ARMOR_MSG if i >= 0 and i < list.size() and is_crab(list[i]) else RETREAT_MSG

static func base_hp(kind: StringName) -> int:
	return CreatureTable.hp(kind)   # T425: aus data/creatures.gd

## Leben mit Variante (T154) und Inseltyp (T306): Grundleben x Faktor (Variante x Insel, hoechstens 2,5; auf 0,1 gerundet).
static func max_hp(cr: Dictionary) -> float:
	return snappedf(float(base_hp(cr.get("kind", &""))) * IslandEnemies.hp_factor(cr.get("isle", &"heimat"), float(VARIANTS[int(cr.get("var", 1))]["hp"])), 0.1)

## Schaden in VIERTELN (T158) mit Variante (T154): Grundschaden in Herzen x 4 x Faktor, auf das naechste Viertel gerundet, mindestens 1.
## Nachtkreatur 4, Steinlaeufer/Waechter/Wolf 8, Riese 12 Viertel (Variante B); z. B. A 0,7 x 4 = 2,8 -> 3, D 1,6 x 8 = 12,8 -> 13.
static func dmg_of(cr: Dictionary, base: int) -> int:
	return maxi(1, roundi(float(base * Vitals.QUARTERS) * IslandEnemies.dmg_factor(cr.get("isle", &"heimat"), float(VARIANTS[int(cr.get("var", 1))]["dmg"]))))   # T306: x Insel, hoechstens 2,0

static func variant_name(cr: Dictionary) -> String:
	return VARIANTS[int(cr.get("var", 1))]["name"]

## T154: Zone nach Entfernung zum Start: &"near" (< VAR_NEAR), &"outer" (ab dem Riesenring, mindestens VAR_NEAR), sonst &"mid".
func variant_zone(d: float) -> StringName:
	if d < VAR_NEAR:
		return &"near"
	var outer: float = maxf(float(bands["giant"][0]) if bands.has("giant") else 1e9, VAR_NEAR)
	return &"outer" if d >= outer else &"mid"

## Pruefstand: >= 0 setzt alle Kreaturen auf diese Variante (Typ-Pruefungen messen die Grundwerte in B; die Varianten prueft variant_check).
static var test_variant := -1

## T154: Variante 0..3 fuer Kreatur i in `zone` (gewichtet nach VAR_WEIGHTS, fester Seed).
static func pick_variant(seed_v: int, i: int, zone: StringName) -> int:
	var wts: Array = VAR_WEIGHTS[zone]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, 154, i])
	var r := rng.randf() * float(wts[0] + wts[1] + wts[2] + wts[3])
	var v := 0
	while v < 3 and r >= float(wts[v]):
		r -= float(wts[v])
		v += 1
	return v

## T154: jeder Kreatur eine Variante nach ihrer Entfernung zum Start (fester Seed je Kreatur), Leben neu. Gibt {zone: {A: n, ...}}.
func assign_variants(seed_v: int, start: Vector2) -> Dictionary:
	var count := {}
	for i in list.size():
		var cr := list[i]
		var home: Vector3 = cr["home"]
		var zone := variant_zone(Vector2(home.x - start.x, home.z - start.y).length())
		var v := test_variant if test_variant >= 0 else pick_variant(seed_v, i, zone)
		if Dragon.is_dragon(cr):
			v = 1   # T335: eine Fassung
		cr["var"] = v
		cr["isle"] = &"heimat" if is_ember(cr) or Dragon.is_dragon(cr) else isle   # T306: Praegung des Segments (T334: der Glutgeist lebt nur auf dem Vulkan - seine Werte gelten unveraendert)
		cr["hp"] = max_hp(cr)
		cr["hp0"] = cr["hp"]   # T433: Vollleben dieser Kreatur (Register speichert nur Abweichungen)
		if not count.has(zone):
			count[zone] = {"A": 0, "B": 0, "C": 0, "D": 0}
		count[zone][VARIANTS[v]["name"]] += 1
	_rebuild()
	return count

## T153: Entfernungsringe fuer Wolf und Riese um `start`: {"wolf": [lo, hi], "giant": [lo, hi], "far": fernstes Land, "meters": bool}.
static func beast_bands(f: HeightField, start: Vector2) -> Dictionary:
	var half: float = f.config.size_m * 0.5
	var step: float = f.config.size_m / 120.0
	var ds: Array[float] = []
	var x := -half
	while x <= half:
		var z := -half
		while z <= half:
			if f.above_water_at(x, z) >= 1.0:
				ds.append(Vector2(x - start.x, z - start.y).length())
			z += step
		x += step
	ds.sort()
	var far: float = ds[-1] if not ds.is_empty() else 0.0
	if far >= BAND_METERS_FROM:
		return {"wolf": [1100.0, 1800.0], "giant": [1800.0, 1e9], "far": far, "meters": true}
	var q := func(p: float) -> float: return ds[clampi(int(p * (ds.size() - 1)), 0, ds.size() - 1)] if not ds.is_empty() else 0.0
	return {"wolf": [q.call(0.67), q.call(0.90)], "giant": [q.call(0.90), 1e9], "far": far, "meters": false}

## T153: Woelfe und Riesen (Zahlen in IslandEnemies.COUNTS) in ihren Ringen; Riesen bevorzugt hoch (Berg). Je Art mindestens 80/150 m auseinander, 40 m weg von Ruinen.
## Haengt sie hinten an (Indizes der anderen bleiben). Gibt {wolf, giant} (Zahlen).
var bands := {}
func generate_beasts(seed_v: int, start: Vector2) -> Dictionary:
	bands = beast_bands(terrain, start)
	var half: float = terrain.config.size_m * 0.5
	var step: float = maxf(terrain.config.size_m / 160.0, 8.0)
	var cands := {&"wolf": [], &"giant": []}
	var x := -half
	while x <= half:
		var z := -half
		while z <= half:
			if terrain.above_water_at(x, z) >= 2.0 and slope_deg(terrain, x, z) <= 30.0:
				var d := Vector2(x - start.x, z - start.y).length()
				for k: StringName in cands:
					var b: Array = bands[str(k)]
					if d >= b[0] and d < b[1]:
						cands[k].append(Vector3(x, terrain.plan_height_at(x, z), z))
			z += step
		x += step
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, 153])
	cands[&"giant"].sort_custom(func(a, b): return a.y > b.y)   # Bergriese: die hoechsten Stellen zuerst
	var out := {}
	for k: StringName in [&"wolf", &"giant"]:
		var pool: Array = cands[k]
		var want: int = IslandEnemies.counts(isle)[str(k)]   # T306: je Inseltyp (Zahlen in IslandEnemies.COUNTS)
		var gap := 80.0 if k == &"wolf" else 150.0
		var chosen: Array[Vector3] = []
		var tries := 0
		while chosen.size() < want and not pool.is_empty() and tries < 600:
			tries += 1
			var c: Vector3 = pool[rng.randi() % pool.size()] if k == &"wolf" else pool[mini(tries - 1, pool.size() - 1)]
			var ok := true
			for o in chosen:
				if Vector2(o.x - c.x, o.z - c.z).length() < gap:
					ok = false
			if ok and ruins != null:
				for site in ruins.sites:
					if Vector2(site["pos"].x - c.x, site["pos"].z - c.z).length() < 40.0:
						ok = false
			if ok:
				chosen.append(c)
			if k == &"giant" and tries >= pool.size():
				break
		for c in chosen:
			var r2 := RandomNumberGenerator.new()
			r2.seed = hash([seed_v, 153, str(k), list.size()])
			list.append({"kind": k, "home": c, "pos": c, "yaw": r2.randf() * TAU, "state": &"rest", "t": 2.0, "cd": 0.0, "hp": max_hp({"kind": k}), "rng": r2,
				"respawn": 0.0, "moved": 0.0, "flash": 0.0, "kb": 0.0, "atk": &"", "at": 0.0, "scent": -1.0})
		out[str(k)] = chosen.size()
	_rebuild()
	return out

## Ruinen mit Waechtern. T210: die Truhe teilt die Waechter der Werkstatt; T159: das Plateau des Bernsteinherzens hat keine (die Gefahr sind Wolf und Riese).
func guard_sites() -> Array:
	if ruins == null:
		return []
	return ruins.all_sites().filter(func(s): return s.get("fund", &"") != &"" and not s.get("tutorial", false) and not s.get("kind", &"") in [&"plateau", &"workshop_chest"])

## T151: zwei Waechter je Ruine mit Fundstueck (nicht an der Tutorial-Ruine: der erste Fund bleibt ohne Kampf erreichbar). Posten links/rechts vom Sockel,
## aus Mauern herausgeschoben. Haengt sie hinten an (Indizes der anderen bleiben). Gibt die Zahl zurueck.
func generate_guards(seed_v: int) -> int:
	var n := 0
	if ruins == null:
		return 0
	for site in guard_sites():
		var relic: Vector3 = site["relic"]
		var center: Vector3 = site["pos"]
		var out := Vector2(relic.x - center.x, relic.z - center.z)
		var side := Vector2(-out.y, out.x).normalized() if out.length() > 0.5 else Vector2.RIGHT
		var sid := StringName(site["id"])
		guard_groups[sid] = {"awake": false, "aggro": false, "away": 0.0, "next_atk": 0.0, "gx": relic.x, "gz": relic.z}
		for k in 2:
			var q := Vector2(relic.x, relic.z) + side * G_POST * (1.0 if k == 0 else -1.0)
			q = ruins.push_out(q, terrain.plan_height_at(q.x, q.y), BODY_R * G_SCALE, 1.0, 0.3)
			var post := Vector3(q.x, terrain.plan_height_at(q.x, q.y), q.y)
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([seed_v, 151, str(sid), k])
			var face := atan2(relic.z - post.z, relic.x - post.x) + PI   # blickt vom Sockel weg (bewacht ihn)
			list.append({"kind": &"guard", "site": sid, "home": post, "pos": post, "yaw": face, "state": &"dormant", "t": 0.0, "cd": 0.0, "hp": G_HP, "rng": rng,
				"respawn": 0.0, "moved": 0.0, "flash": 0.0, "kb": 0.0, "atk": &"", "at": 0.0})
			n += 1
	_rebuild()
	return n

## T151: Fundstueck an dieser Ruine genommen (oder Spielstand mit genommenem Fundstueck): die Waechter erwachen. Gibt true, wenn es dort Waechter gibt.
func wake_site(site: StringName) -> bool:
	if not guard_groups.has(site):
		return false
	guard_groups[site]["awake"] = true
	for cr in list:
		if is_guard(cr) and cr["site"] == site and cr["state"] == &"dormant":
			cr["state"] = &"idle"
	return true

func guards_of(site: StringName) -> Array[int]:
	var out: Array[int] = []
	for i in list.size():
		if is_guard(list[i]) and list[i]["site"] == site:
			out.append(i)
	return out

## Steht (x, z) im Schlagkegel des Waechters? (yaw = Blickwinkel in der xz-Ebene, atan2(dz, dx))
static func guard_cone(cr: Dictionary, x: float, z: float) -> bool:
	var d := Vector2(x - cr["pos"].x, z - cr["pos"].z)
	if d.length() > G_HIT_R:
		return false
	if d.length() < 0.001:
		return true
	return d.normalized().dot(Vector2(cos(float(cr["yaw"])), sin(float(cr["yaw"])))) >= cos(deg_to_rad(G_CONE_DEG))

## Neigung des Gelaendes bei (x, z) in Grad (groesste Steigung aus Mittendifferenzen ueber 2 m).
static func slope_deg(f: HeightField, x: float, z: float) -> float:
	var gx := (f.plan_height_at(x + 1.0, z) - f.plan_height_at(x - 1.0, z)) / 2.0
	var gz := (f.plan_height_at(x, z + 1.0) - f.plan_height_at(x, z - 1.0)) / 2.0
	return rad_to_deg(atan(sqrt(gx * gx + gz * gz)))

## T150: Steinlaeufer an Felshaengen (Neigung > R_HABITAT_DEG, Land), im Ring R_BAND_LO..R_BAND_HI um den Start, sonst (zu kleine Welt) ab R_HOME_MIN.
## Hoechstens `count`, je mindestens 90 m voneinander. Haengt sie hinter die Ruinen-Kreaturen an (Indizes bleiben stabil). Gibt die Zahl zurueck.
func generate_runners(seed_v: int, start: Vector2, count: int = 4) -> int:
	count = roundi(count * float(IslandEnemies.counts(isle)["runner"]))   # T306: Fels doppelt, Tropen/Moor halb
	var cands: Array[Vector2] = []
	var extent := 560.0
	var step := 14.0
	var ox := -extent
	while ox <= extent:
		var oz := -extent
		while oz <= extent:
			var d := Vector2(ox - start.x, oz - start.y).length()
			if d >= R_HOME_MIN and terrain.above_water_at(ox, oz) >= 2.0 and slope_deg(terrain, ox, oz) >= R_HABITAT_DEG + 2.0 and slope_deg(terrain, ox, oz) <= 38.0:
				cands.append(Vector2(ox, oz))
			oz += step
		ox += step
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, 150])
	var pool: Array[Vector2] = []
	for c in cands:
		var d := (c - start).length()
		if d >= R_BAND_LO and d <= R_BAND_HI:
			pool.append(c)
	if pool.size() < count:
		pool = cands
	var chosen: Array[Vector2] = []
	var tries := 0
	while chosen.size() < count and not pool.is_empty() and tries < 400:
		tries += 1
		var c: Vector2 = pool[rng.randi() % pool.size()]
		var ok := true
		for o in chosen:
			if o.distance_to(c) < 90.0:
				ok = false
		if ok and ruins != null:
			for site in ruins.sites:
				if Vector2(site["pos"].x - c.x, site["pos"].z - c.y).length() < 40.0:
					ok = false
		if ok:
			chosen.append(c)
	for k in chosen.size():
		var c := chosen[k]
		var home := Vector3(c.x, terrain.plan_height_at(c.x, c.y), c.y)
		var r2 := RandomNumberGenerator.new()
		r2.seed = hash([seed_v, 151, k])
		list.append({"kind": &"runner", "home": home, "pos": home, "yaw": r2.randf() * TAU, "state": &"rest", "t": 2.0, "cd": 0.0, "hp": R_HP, "rng": r2, "respawn": 0.0, "moved": 0.0, "flash": 0.0, "kb": 0.0, "atk": &"", "at": 0.0, "flat_t": 0.0, "lx": 0.0, "lz": 0.0, "jx": 0.0, "jz": 0.0})
	_rebuild()
	return chosen.size()

## T330: Krabbenpanzer in Gruppen zu 2-3 auf flachem Sand (CRAB_BEACH_LO..CRAB_SAND_H ueber dem Wasser), nur wo die Inseltabelle "crab" nennt (Tropen).
## Nach den Riesen und vor den Zusaetzen (generate_extra zaehlt sie nicht mit). Gibt die Zahl der Krabben zurueck.
func generate_crabs(seed_v: int, start: Vector2) -> int:
	var groups: int = int(IslandEnemies.counts(isle).get("crab", 0))
	if groups <= 0:
		return 0
	var cands: Array[Vector2] = []
	var extent: float = minf(EXTRA_REACH, terrain.config.size_m * 0.5 - 20.0)
	var step := 12.0
	var ox := -extent
	while ox <= extent:
		var oz := -extent
		while oz <= extent:
			if Vector2(ox - start.x, oz - start.y).length() >= R_HOME_MIN and crab_beach(ox, oz, CRAB_SAND_H) and slope_deg(terrain, ox, oz) <= CRAB_FLAT_DEG:
				cands.append(Vector2(ox, oz))
			oz += step
		ox += step
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, 330])
	var chosen: Array[Vector2] = []
	var n := 0
	var tries := 0
	while chosen.size() < groups and not cands.is_empty() and tries < 600:
		tries += 1
		var c: Vector2 = cands[rng.randi() % cands.size()]
		if chosen.any(func(o): return o.distance_to(c) < CRAB_GROUP_GAP):
			continue
		if ruins != null and ruins.all_sites().any(func(s): return Vector2(s["pos"].x, s["pos"].z).distance_to(c) < 20.0):
			continue
		var want := 2 + rng.randi() % 2
		if SEG_MAX_CREATURES - list.size() - reserved("crab") - want < (groups - chosen.size() - 1) * CRAB_MIN:   # T549: lieber Paare als fehlende Gruppen
			want = CRAB_MIN
		var spots: Array[Vector2] = [c]
		for t in 60:
			if spots.size() >= want:
				break
			var q := c + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(2.0, 5.0)
			if crab_beach(q.x, q.y, CRAB_SAND_H) and slope_deg(terrain, q.x, q.y) <= CRAB_FLAT_DEG and not spots.any(func(s): return s.distance_to(q) < 1.5):
				spots.append(q)
		if spots.size() < 2 or list.size() + spots.size() > SEG_MAX_CREATURES:
			continue
		chosen.append(c)
		for s in spots:
			var home := Vector3(s.x, terrain.plan_height_at(s.x, s.y), s.y)
			var r2 := RandomNumberGenerator.new()
			r2.seed = hash([seed_v, 330, n])
			list.append({"kind": &"crab", "home": home, "pos": home, "yaw": r2.randf() * TAU, "state": &"rest", "t": 2.0, "cd": 0.0, "hp": base_hp(&"crab"), "rng": r2,
				"respawn": 0.0, "moved": 0.0, "flash": 0.0, "kb": 0.0, "atk": &"", "at": 0.0})
			n += 1
	_rebuild()
	return n

## T330: Strand - Land zwischen CRAB_BEACH_LO und `top` ueber dem Wasser.
func crab_beach(x: float, z: float, top: float = CRAB_BEACH_H) -> bool:
	var h := terrain.above_water_at(x, z)
	return h >= CRAB_BEACH_LO and h <= top

## T331: je Nordinsel zwei Rudel aus Leitwolf + 3-4 Frostwoelfen im Wolfsring (bands, nach generate_beasts), Rudel >= PACK_GAP auseinander.
## "pid" (Rudelnummer) geht an den Hub. Gibt die Zahl der Tiere zurueck.
const PACK_GAP := 150.0
func generate_frost(seed_v: int, start: Vector2) -> int:
	var packs_n: int = int(IslandEnemies.counts(isle).get("frost", 0))
	if packs_n <= 0:
		return 0
	var band: Array = bands.get("wolf", [R_HOME_MIN, EXTRA_REACH])
	var cands: Array[Vector2] = []
	var far: Array[Vector2] = []   # Ausweichliste, wenn der Ring zu klein ist
	var half: float = terrain.config.size_m * 0.5 - 30.0
	var step: float = maxf(terrain.config.size_m / 160.0, 8.0)
	var ox := -half
	while ox <= half:
		var oz := -half
		while oz <= half:
			var d := Vector2(ox - start.x, oz - start.y).length()
			if d >= R_HOME_MIN and terrain.above_water_at(ox, oz) >= 2.0 and slope_deg(terrain, ox, oz) <= 25.0:
				far.append(Vector2(ox, oz))
				if d >= float(band[0]) and d < float(band[1]):
					cands.append(Vector2(ox, oz))
			oz += step
		ox += step
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, 331])
	var chosen: Array[Vector2] = []
	var n := 0
	var tries := 0
	while chosen.size() < packs_n and tries < 900:
		tries += 1
		var pool: Array[Vector2] = cands if tries < 500 and not cands.is_empty() else far
		if pool.is_empty():
			break
		var c: Vector2 = pool[rng.randi() % pool.size()]
		if chosen.any(func(o): return o.distance_to(c) < PACK_GAP):
			continue
		if ruins != null and ruins.all_sites().any(func(s): return Vector2(s["pos"].x, s["pos"].z).distance_to(c) < 40.0):
			continue
		var want := 4 + rng.randi() % 2   # Leitwolf + 3..4
		var spots: Array[Vector2] = [c]
		for t in 80:
			if spots.size() >= want:
				break
			var q := c + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(3.0, 8.0)
			if terrain.above_water_at(q.x, q.y) >= 2.0 and slope_deg(terrain, q.x, q.y) <= 30.0 and not spots.any(func(s): return s.distance_to(q) < 2.0):
				spots.append(q)
		if spots.size() < 4 or list.size() + spots.size() > SEG_MAX_CREATURES:
			continue
		for k in spots.size():
			var home := Vector3(spots[k].x, terrain.plan_height_at(spots[k].x, spots[k].y), spots[k].y)
			var r2 := RandomNumberGenerator.new()
			r2.seed = hash([seed_v, 331, n])
			var kind: StringName = &"alpha" if k == 0 else &"frostwolf"
			list.append({"kind": kind, "pid": chosen.size(), "home": home, "pos": home, "yaw": r2.randf() * TAU, "state": &"rest", "t": 2.0, "cd": 0.0, "hp": base_hp(kind), "rng": r2,
				"respawn": 0.0, "moved": 0.0, "flash": 0.0, "kb": 0.0, "atk": &"", "at": 0.0, "scent": -1.0})
			n += 1
		chosen.append(c)
	_rebuild()
	return n

## T332: Wassertiefe an (x, z), 0 an Land.
func water_depth(x: float, z: float) -> float:
	return maxf(terrain.water_surface_at(x, z) - terrain.plan_height_at(x, z), 0.0)

## T332: Uferkarte um `home` (Format siehe LZ-Konstanten): Abstandstransformation auf einem 1-m-Raster, SHORE_PAD Zellen Rand ringsum.
func shore_map(home: Vector3) -> String:
	var m := SHORE_N + 2 * SHORE_PAD
	var half := m / 2
	var d := PackedFloat32Array()
	d.resize(m * m)
	for j in m:
		for i in m:
			d[j * m + i] = 0.0 if water_depth(home.x + i - half, home.z + j - half) > 0.05 else 1e6
	for pass_i in 2:
		var order: Array = range(m) if pass_i == 0 else range(m - 1, -1, -1)
		var s := 1 if pass_i == 0 else -1
		for j: int in order:
			for i: int in order:
				var k := j * m + i
				for n: Array in [[-s, 0, 1.0], [0, -s, 1.0], [-s, -s, 1.4142], [s, -s, 1.4142]]:
					var x: int = i + n[0]
					var y: int = j + n[1]
					if x >= 0 and y >= 0 and x < m and y < m:
						d[k] = minf(d[k], d[y * m + x] + n[2])
	var out := PackedByteArray()
	out.resize(SHORE_N * SHORE_N)
	for j in SHORE_N:
		for i in SHORE_N:
			var v: float = d[(j + SHORE_PAD) * m + i + SHORE_PAD]
			out[j * SHORE_N + i] = 48 + mini(roundi(maxf(v - 0.5, 0.0) * 2.0), 60)
	return out.get_string_from_ascii()

## T332: Abstand (m) von (x, z) zum Wasser laut Uferkarte (bilinear); ausserhalb der Karte 99.
static func shore_at(cr: Dictionary, x: float, z: float) -> float:
	var home: Vector3 = cr["home"]
	var fx := x - home.x + SHORE_N / 2
	var fz := z - home.z + SHORE_N / 2
	if fx < 0.0 or fz < 0.0 or fx > SHORE_N - 1 or fz > SHORE_N - 1:
		return 99.0
	var s: String = cr["shore"]
	var i := mini(int(fx), SHORE_N - 2)
	var j := mini(int(fz), SHORE_N - 2)
	var v := func(a: int, b: int) -> float: return float(s.unicode_at(b * SHORE_N + a) - 48) * 0.5
	return lerpf(lerpf(v.call(i, j), v.call(i + 1, j), fx - i), lerpf(v.call(i, j + 1), v.call(i + 1, j + 1), fx - i), fz - j)

## T332: je Moor-/Tropeninsel Echsen im Flachwasser (0,4-1,5 m) nahe am Ufer, >= 40 m auseinander. Gibt ihre Zahl zurueck.
func generate_lizards(seed_v: int, start: Vector2) -> int:
	var want: int = int(IslandEnemies.counts(isle).get("lizard", 0))
	if want <= 0:
		return 0
	var cands: Array[Vector2] = []
	var extent: float = minf(EXTRA_REACH, terrain.config.size_m * 0.5 - 30.0)
	var ox := -extent
	while ox <= extent:
		var oz := -extent
		while oz <= extent:
			if Vector2(ox - start.x, oz - start.y).length() >= R_HOME_MIN:
				var dp := water_depth(ox, oz)
				if dp >= LZ_DEPTH_LO and dp <= LZ_DEPTH_HI:
					for k in 8:   # Land in hoechstens 8 m
						var q := Vector2(ox, oz) + Vector2.from_angle(k * TAU / 8.0) * 8.0
						if water_depth(q.x, q.y) <= 0.05:
							cands.append(Vector2(ox, oz))
							break
			oz += 7.0
		ox += 7.0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, 332])
	var chosen: Array[Vector2] = []
	var tries := 0
	while chosen.size() < want and not cands.is_empty() and tries < 800 and list.size() < SEG_MAX_CREATURES:
		tries += 1
		var c: Vector2 = cands[rng.randi() % cands.size()]
		if chosen.any(func(o): return o.distance_to(c) < 40.0):
			continue
		var home := Vector3(c.x, lizard_y(c.x, c.y), c.y)
		var r2 := RandomNumberGenerator.new()
		r2.seed = hash([seed_v, 332, chosen.size()])
		list.append({"kind": &"lizard", "home": home, "pos": home, "yaw": r2.randf() * TAU, "state": &"rest", "t": 2.0, "cd": 0.0, "hp": base_hp(&"lizard"), "rng": r2,
			"respawn": 0.0, "moved": 0.0, "flash": 0.0, "kb": 0.0, "atk": &"", "at": 0.0, "shore": shore_map(home), "away": 0.0})
		chosen.append(c)
	_rebuild()
	return chosen.size()

## T332: Schritt der Echse: ueberall, wo sie hoechstens LZ_CHASE_LAND vom Wasser ist; Module halten sie auf.
func _lizard_walk(cr: Dictionary, ang: float, dist: float) -> bool:
	var pos: Vector3 = cr["pos"]
	var q := Vector2(pos.x + cos(ang) * dist, pos.z + sin(ang) * dist)
	if builder != null:
		q = _sweep(Vector2(pos.x, pos.z), q, pos.y, body_r(cr))
	if shore_at(cr, q.x, q.y) > LZ_CHASE_LAND:
		return false
	cr["moved"] += Vector2(q.x - pos.x, q.y - pos.z).length()
	cr["pos"] = Vector3(q.x, lizard_y(q.x, q.y), q.y)
	return true

## T332: Hoehe der Echse: an Land der Boden, im Wasser schwimmt sie (so sitzen Hieb und Pfeil dort, wo man sie sieht).
func lizard_y(x: float, z: float) -> float:
	return maxf(terrain.height_at(x, z), terrain.water_surface_at(x, z) - LZ_H * LZ_SWIM)

## T332: Tempo dieses Orts (Wasser schnell, Land langsam) mit dem Faktor des Inseltyps.
func _lizard_speed(cr: Dictionary) -> float:
	var pos: Vector3 = cr["pos"]
	return (LZ_WATER_SPEED if shore_at(cr, pos.x, pos.z) <= 0.25 else LZ_SPEED) * IslandEnemies.speed_factor(cr.get("isle", &"heimat"))

func _in_boat() -> bool:
	return player != null and player.get("riding") != null and int(player.get("riding")) >= 0

## T332: Sumpfechse. Lauert an der Heimat; wer hoechstens LZ_SHORE_ATTACK vom Ufer steht oder schwimmt (nicht im Boot), wird gejagt und geschnappt
## (LZ_WINDUP_S Maul auf). An Land hoechstens LZ_CHASE_LAND weit; bleibt der Spieler dahinter, geht sie nach LZ_GIVEUP_S heim.
func _lizard_step(i: int, cr: Dictionary, dt: float, ppos: Vector3) -> void:
	var pos: Vector3 = cr["pos"]
	var here := Vector2(pos.x, pos.z)
	var there := Vector2(ppos.x, ppos.z)
	var dist := here.distance_to(there) if is_finite(ppos.x) else 1e9
	if cr["atk"] != &"":
		cr["at"] += dt
		if cr["atk"] == &"windup":
			if is_finite(ppos.x):
				cr["yaw"] = (there - here).angle()
			if cr["at"] >= LZ_WINDUP_S:
				var near: bool = dist <= LZ_REACH * STRIKE_REACH and not _in_boat() and not walled(cr, ppos)
				var blocked := near and shield_blocks(shield_up, player_yaw, ppos, pos, shield_half)
				var hurt: bool = near and not blocked and vitals != null and _hurt(cr, dmg_of(cr, int(CreatureTable.row(&"lizard")["angriff"]["schaden"])))
				cr["atk"] = &"strike"
				cr["at"] = 0.0
				cr["cd"] = LZ_CD
				attack_struck.emit(i, hurt)
		elif cr["atk"] == &"strike":
			if cr["at"] >= STRIKE_S:
				cr["atk"] = &"recover"
				cr["at"] = 0.0
		elif cr["at"] >= RECOVER_S:
			cr["atk"] = &""
			cr["at"] = 0.0
		return
	cr.erase("prov")   # ein Pfeil reizt sie (Jagd), ohne fremden Weg
	var prey: bool = is_finite(ppos.x) and not _in_boat()
	var shore: float = shore_at(cr, there.x, there.y) if prey else 99.0
	if cr["state"] != &"chase" and prey and shore <= LZ_SHORE_ATTACK and dist <= LZ_SIGHT:
		cr["state"] = &"chase"
		cr["away"] = 0.0
	if cr["state"] == &"chase":
		cr["away"] = 0.0 if prey and shore <= LZ_CHASE_LAND + LZ_REACH else float(cr["away"]) + dt
		if not prey or dist > LZ_LOSE or float(cr["away"]) >= LZ_GIVEUP_S:
			cr["state"] = &"return"
			return
		var ang := (there - here).angle()
		cr["yaw"] = ang
		if dist > LZ_REACH * 0.9:
			var step := minf(_lizard_speed(cr) * dt, dist - LZ_REACH * 0.8)
			for off in [0.0, 0.6, -0.6, 1.2, -1.2]:
				if _lizard_walk(cr, ang + off, step):
					break
		elif cr["cd"] <= 0.0:
			cr["atk"] = &"windup"
			cr["at"] = 0.0
			attack_started.emit(i)
		return
	if cr["state"] == &"return":
		var home: Vector3 = cr["home"]
		var back := Vector2(home.x, home.z) - here
		if back.length() < 0.5:
			cr["state"] = &"rest"
		else:
			cr["yaw"] = back.angle()
			_lizard_walk(cr, back.angle(), minf(_lizard_speed(cr) * dt, back.length()))

## T333: Spieler unter einem Dach oder in einem Haus (Modul senkrecht ueber dem Kopf) - kein Sturz.
func player_roofed(ppos: Vector3) -> bool:
	if builder == null or not is_finite(ppos.x):
		return false
	var hit_up: Dictionary = builder.raycast(ppos + Vector3(0, 1.7, 0), Vector3.UP)
	return not hit_up.is_empty() and int(hit_up.get("uid", -1)) >= 0

## T333: je Felsinsel Adler ueber den steilsten Stellen (Klippen), >= 45 m auseinander. Gibt ihre Zahl zurueck.
func generate_eagles(seed_v: int, start: Vector2) -> int:
	var want: int = int(IslandEnemies.counts(isle).get("eagle", 0))
	if want <= 0:
		return 0
	var cands: Array = []   # [Schwankung unter der Bahn, Steilheit der Klippe daneben, Punkt, Basishoehe]
	var extent: float = minf(EXTRA_REACH, terrain.config.size_m * 0.5 - 40.0)
	var ox := -extent
	while ox <= extent:
		var oz := -extent
		while oz <= extent:
			if Vector2(ox - start.x, oz - start.y).length() >= R_HOME_MIN and terrain.above_water_at(ox, oz) > 2.0:
				var lo: float = terrain.plan_height_at(ox, oz)
				var hi := lo
				var cliff := 0.0
				for k in 16:
					var d := Vector2.from_angle(TAU * k / 16.0)
					var h: float = terrain.plan_height_at(ox + d.x * EA_ORBIT, oz + d.y * EA_ORBIT)
					lo = minf(lo, h)
					hi = maxf(hi, h)
					cliff = maxf(cliff, absf(terrain.plan_height_at(ox + d.x * 24.0, oz + d.y * 24.0) - terrain.plan_height_at(ox + d.x * 18.0, oz + d.y * 18.0)) / 6.0)
				cands.append([hi - lo, cliff, Vector2(ox, oz), (hi + lo) * 0.5])
			oz += 9.0
		ox += 9.0
	# erst flache Bahnen mit der steilsten Klippe daneben; reicht das nicht, die flachsten
	cands.sort_custom(func(a, b):
		var fa: bool = a[0] <= EA_FLAT
		if fa != (b[0] <= EA_FLAT):
			return fa
		var ka: float = -a[1] if fa else a[0]
		var kb: float = -b[1] if fa else b[0]
		return ka < kb if ka != kb else (a[2] as Vector2) < (b[2] as Vector2))
	var chosen: Array[Vector2] = []
	for e: Array in cands:
		if chosen.size() >= want or list.size() >= SEG_MAX_CREATURES:
			break
		var c: Vector2 = e[2]
		if chosen.any(func(o): return o.distance_to(c) < 45.0):
			continue
		var r2 := RandomNumberGenerator.new()
		r2.seed = hash([seed_v, 333, chosen.size()])
		var home := Vector3(c.x, terrain.plan_height_at(c.x, c.y), c.y)
		var orb := r2.randf() * TAU
		var q := c + Vector2.from_angle(orb) * EA_ORBIT
		var base: float = e[3]
		for k in 72:   # T560: der gezeichnete Boden ragt an Klippen ueber die Rechenhoehe - auch am tiefsten Punkt der Bahn (EA_MID - EA_SWING) bleiben EA_LOW m Luft
			var d := c + Vector2.from_angle(TAU * k / 72.0) * EA_ORBIT
			base = maxf(base, terrain.height_at(d.x, d.y) + EA_LOW - EA_MID + EA_SWING + 0.1)
		list.append({"kind": &"eagle", "home": home, "pos": Vector3(q.x, base + EA_MID, q.y), "yaw": orb + PI / 2.0, "state": &"patrol", "t": 2.0, "cd": 0.0, "base": base,
			"hp": base_hp(&"eagle"), "rng": r2, "respawn": 0.0, "moved": 0.0, "flash": 0.0, "kb": 0.0, "atk": &"", "at": 0.0, "alt": EA_MID, "orb": orb, "dcd": 0.0})
		chosen.append(c)
	_rebuild()
	return chosen.size()

static func eagle_cruise(orb: float) -> float:
	return EA_MID + EA_SWING * sin(orb * 0.37)

## Welthoehe zu "alt": ab EA_LOW zaehlt die feste Basishoehe der Klippe (kein Springen mit dem Gelaende), darunter geht sie in den Boden darunter ueber.
func eagle_y(cr: Dictionary, x: float, z: float, alt: float) -> float:
	var ground: float = terrain.height_at(x, z)
	return alt + lerpf(ground, float(cr["base"]), clampf(alt / EA_LOW, 0.0, 1.0))

## Umkehrung: "alt", mit dem der Adler bei (x, z) auf der Welthoehe y ist.
func eagle_alt(cr: Dictionary, x: float, z: float, y: float) -> float:
	var ground: float = terrain.height_at(x, z)
	var base: float = cr["base"]
	if y - base >= EA_LOW:
		return y - base
	return maxf((y - ground) / maxf(1.0 + (base - ground) / EA_LOW, 0.2), 0.0)

## Adler auf Grundriss `at` mit Hoehe `alt` setzen.
func _eagle_set(cr: Dictionary, at: Vector2, alt: float) -> void:
	cr["alt"] = alt
	cr["pos"] = Vector3(at.x, eagle_y(cr, at.x, at.y, alt), at.y)

## T333: Ablauf eines Adlers. atk: "" kreisen, windup Schrei, dive Sturz, ground am Boden, rise Steigen.
func _eagle_step(i: int, cr: Dictionary, dt: float, ppos: Vector3) -> void:
	var pos: Vector3 = cr["pos"]
	var here := Vector2(pos.x, pos.z)
	var alt: float = cr["alt"]
	var prey: bool = is_finite(ppos.x)
	var there := Vector2(ppos.x, ppos.z) if prey else here
	var dist := here.distance_to(there) if prey else 1e9
	var p_alt: float = eagle_alt(cr, ppos.x, ppos.z, ppos.y + 0.8) if prey else 0.0   # Ziel des Sturzes
	cr["dcd"] = maxf(float(cr["dcd"]) - dt, 0.0)
	var atk: StringName = cr["atk"]
	var home: Vector3 = cr["home"]
	if atk == &"" or atk == &"rise":
		cr["orb"] = float(cr["orb"]) + EA_SPEED / EA_ORBIT * dt
		var goal := Vector2(home.x, home.z) + Vector2.from_angle(cr["orb"]) * EA_ORBIT
		var next := here.move_toward(goal, EA_SPEED * dt)
		if next.distance_to(here) > 0.001:
			cr["yaw"] = (next - here).angle()
		cr["moved"] += next.distance_to(here)
		_eagle_set(cr, next, move_toward(alt, eagle_cruise(cr["orb"]), EA_SPEED * dt))
		cr["state"] = &"patrol"
		if atk == &"rise":
			if cr["alt"] >= EA_LOW:
				cr["atk"] = &""
		elif prey and float(cr["dcd"]) <= 0.0 and dist <= EA_SIGHT and alt >= EA_LOW - 1.0 and not player_roofed(ppos):
			cr["atk"] = &"windup"
			cr["at"] = 0.0
			cr["state"] = &"chase"
			attack_started.emit(i)
			screeched.emit(i)
		return
	cr["at"] += dt
	cr["state"] = &"chase"
	if atk != &"ground" and (not prey or dist > EA_ABORT or player_roofed(ppos)):
		cr["atk"] = &"rise"
		cr["dcd"] = EA_CD
		return
	if atk == &"windup":
		cr["yaw"] = (there - here).angle()
		_eagle_set(cr, here, alt)
		if cr["at"] >= EA_WARN_S:
			cr["atk"] = &"dive"
			cr["at"] = 0.0
	elif atk == &"dive":
		var to := Vector3(there.x - here.x, p_alt - alt, there.y - here.y)
		cr["yaw"] = (there - here).angle()
		var d := to.length()
		var move := to.normalized() * minf(EA_DIVE * dt, d)
		_eagle_set(cr, here + Vector2(move.x, move.z), alt + move.y)
		if d - EA_DIVE * dt <= EA_HIT:
			var blocked := shield_blocks(shield_up, player_yaw, ppos, cr["pos"], shield_half)
			var hurt: bool = not blocked and vitals != null and _hurt(cr, dmg_of(cr, int(CreatureTable.row(&"eagle")["angriff"]["schaden"])))
			var gliding: bool = player != null and player.get("gliding") == true
			if hurt and gliding:
				player.glide_hit(EA_GLIDE_S)
			attack_struck.emit(i, hurt)
			cr["dcd"] = EA_CD
			cr["at"] = 0.0
			if gliding:
				cr["atk"] = &"rise"
			else:
				cr["atk"] = &"ground"
				var back := (here - there).normalized() if here.distance_to(there) > 0.01 else Vector2.RIGHT
				var by := there + back * 0.9
				_eagle_set(cr, by, eagle_alt(cr, by.x, by.y, ppos.y))   # auf Hoehe des Spielers (am Hang nicht tief unter ihm), nie im Boden
				cr["yaw"] = (-back).angle()
		elif cr["at"] > 6.0:
			cr["atk"] = &"rise"
			cr["dcd"] = EA_CD
	elif cr["at"] >= EA_GROUND_S:   # am Boden
		cr["atk"] = &"rise"

## T334: Tiefe, mit der jemand an ppos im Wasser steht oder schwimmt (0 = trocken, auch auf einem Steg darueber).
func wet_depth(ppos: Vector3) -> float:
	if not is_finite(ppos.x) or terrain == null:
		return 0.0
	return maxf(terrain.water_surface_at(ppos.x, ppos.z) - ppos.y, 0.0)

## T334: je Vulkaninsel Glutgeister an trockenen Stellen, >= 40 m auseinander. Gibt ihre Zahl zurueck.
func generate_embers(seed_v: int, start: Vector2) -> int:
	var want: int = int(IslandEnemies.counts(isle).get("ember", 0))
	if want <= 0:
		return 0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, 334])
	var extent: float = minf(EXTRA_REACH * 0.5, terrain.config.size_m * 0.5 - 30.0)
	var chosen: Array[Vector2] = []
	var tries := 0
	while chosen.size() < want and tries < 4000 and list.size() < SEG_MAX_CREATURES:
		tries += 1
		var c := Vector2(rng.randf_range(-extent, extent), rng.randf_range(-extent, extent))
		if c.distance_to(start) < R_HOME_MIN or terrain.above_water_at(c.x, c.y) < 1.5 or water_depth(c.x, c.y) > 0.0 or chosen.any(func(o): return o.distance_to(c) < 40.0):
			continue
		var slope := Vector2(terrain.plan_height_at(c.x + 2.0, c.y) - terrain.plan_height_at(c.x - 2.0, c.y), terrain.plan_height_at(c.x, c.y + 2.0) - terrain.plan_height_at(c.x, c.y - 2.0)).length() / 4.0
		if slope > 0.6 and tries < 3000:
			continue
		var home := Vector3(c.x, terrain.plan_height_at(c.x, c.y) + EM_HOVER, c.y)
		var r2 := RandomNumberGenerator.new()
		r2.seed = hash([seed_v, 334, chosen.size()])
		list.append({"kind": &"ember", "home": home, "pos": home, "yaw": r2.randf() * TAU, "state": &"rest", "t": 2.0, "cd": 0.0, "hp": base_hp(&"ember"), "rng": r2,
			"respawn": 0.0, "moved": 0.0, "flash": 0.0, "kb": 0.0, "atk": &"", "at": 0.0, "rain_t": 0.0})
		chosen.append(c)
	_rebuild()
	return chosen.size()

## T335: je Vulkaninsel mit Krater ein Drache; `dead`: schon besiegt. Gibt seine Zahl zurueck.
func generate_dragon(dead: bool = false) -> int:
	if isle != &"vulkan" or not terrain.has_crater() or list.size() >= SEG_MAX_CREATURES:
		return 0
	var c := terrain.crater
	var cr := Dragon.make(Vector3(c.x, terrain.plan_height_at(c.x, c.y), c.y))
	if dead:
		cr["state"] = &"dead"
		cr["hp"] = 0.0
		cr["respawn"] = INF
	list.append(cr)
	_rebuild()
	_dragon_signal(c, cr["home"].y)
	return 1

## Von weitem zu sehen: Rauchsaeule und Glut ueber dem Krater, solange er lebt.
func _dragon_signal(c: Vector2, floor_y: float) -> void:
	dragon_sign = Node3D.new()
	dragon_sign.name = "DragonSign"
	dragon_sign.position = Vector3(c.x, floor_y, c.y)
	add_child(dragon_sign)
	var sp := SmokePlume.beacon()
	sp.name = "DragonSmoke"
	sp.height = 70.0
	sp.roof = terrain.CRATER_DEPTH
	sp.size0 = 14.0
	sp.size_grow = 34.0
	sp.vis_end = 3000.0
	sp.fade_from = 2500.0
	sp.color = Color(0.20, 0.17, 0.17)
	dragon_sign.add_child(sp)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.disable_fog = true
	m.albedo_color = Color(1.0, 0.40, 0.08, 0.55)
	var glow := MeshInstance3D.new()
	glow.name = "Glow"
	var sm := SphereMesh.new()
	sm.radius = 18.0
	sm.height = 12.0
	sm.radial_segments = 12
	sm.rings = 4
	glow.mesh = sm
	glow.material_override = m
	glow.visibility_range_begin = 200.0   # nur aus der Ferne: aus der Naehe haengt sonst ein Ball ueber dem Krater
	glow.position = Vector3(0, terrain.CRATER_DEPTH + 3.0, 0)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dragon_sign.add_child(glow)

## T335: der Spielstand sagt "besiegt": still tot (keine Beute, kein Effekt).
func bury_dragon() -> void:
	for cr in list:
		if Dragon.is_dragon(cr):
			cr["state"] = &"dead"
			cr["atk"] = &""
			cr["hp"] = 0.0
			cr["respawn"] = INF
	_sync()

func _dragon_step(i: int, cr: Dictionary, dt: float, ppos: Vector3) -> void:
	cr.erase("prov")
	var what := Dragon.step(cr, dt, ppos)
	_dragon_height(cr)
	if what == &"windup":
		attack_started.emit(i)
		glowed.emit(i)
	elif what == &"fire":
		var hurt: bool = is_finite(ppos.x) and Dragon.hits(cr, ppos.x, ppos.z) and not walled(cr, ppos) and not fire_blocked(ppos, cr["pos"]) and vitals != null and _hurt(cr, dmg_of(cr, Dragon.HEARTS))
		_dragon_blaze(cr)
		attack_struck.emit(i, hurt)

func _dragon_height(cr: Dictionary) -> void:
	var at: Vector3 = cr["pos"]
	cr["pos"] = Vector3(at.x, terrain.height_at(at.x, at.z) + float(cr.get("alt", 0.0)), at.z)

## Feuer sichtbar machen: am Boden rund um ihn, im Flug entlang der Linie.
func _dragon_blaze(cr: Dictionary) -> void:
	var spots: Array[Vector2] = []
	if cr["state"] == &"fly":
		for k in 6:
			spots.append(Vector2(cr["beam"][0], cr["beam"][1]).lerp(Vector2(cr["beam"][2], cr["beam"][3]), k / 5.0))
	else:
		for k in 8:
			spots.append(Vector2(cr["pos"].x, cr["pos"].z) + Vector2.from_angle(TAU * k / 8.0) * Dragon.FIRE_R * 0.7)
	for q in spots:
		burst_fire(Vector3(q.x, terrain.height_at(q.x, q.y) + 0.6, q.y))

## Warnung auf dem Boden: Kreis (Feuerschlag) bzw. Streifen (Strahl) waehrend des Luftholens.
func _update_fire(i: int, cr: Dictionary) -> void:
	if not _fire_marks.has(i):
		return
	var mi: MeshInstance3D = _fire_marks[i]
	var on: bool = cr["atk"] == &"windup" and cr["state"] != &"dead"
	mi.visible = on
	if not on:
		return
	if cr["state"] != &"fly":
		mi.remove_meta("beam")
		_place_ring(mi, Vector3(cr["pos"].x, terrain.height_at(cr["pos"].x, cr["pos"].z), cr["pos"].z))
		_ring_alpha(mi, float(cr["at"]) / Dragon.WINDUP_S)
		return
	var beam: Array = cr["beam"]
	if mi.get_meta("beam", []) != beam:
		mi.set_meta("beam", beam.duplicate())
		mi.remove_meta("at")   # _place_ring baut danach neu
		var a := Vector2(beam[0], beam[1])
		var b := Vector2(beam[2], beam[3])
		var side := (b - a).normalized().orthogonal() * Dragon.BEAM_W / 2.0
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in 15:
			var q: Array[Vector3] = []
			for p: Vector2 in [a.lerp(b, k / 15.0) - side, a.lerp(b, k / 15.0) + side, a.lerp(b, (k + 1) / 15.0) - side, a.lerp(b, (k + 1) / 15.0) + side]:
				q.append(Vector3(p.x, terrain.height_at(p.x, p.y) + 0.25, p.y))
			for j in [0, 1, 2, 1, 3, 2]:
				st.add_vertex(q[j])
		mi.mesh = st.commit()
	_ring_alpha(mi, float(cr["at"]) / Dragon.BEAM_WINDUP_S)

## T334: Schwebehoehe wiederherstellen (Bewegung und Rueckstoss setzen auf den Boden).
func _hover(cr: Dictionary) -> void:
	var at: Vector3 = cr["pos"]
	cr["pos"] = Vector3(at.x, maxf(terrain.height_at(at.x, at.z), terrain.water_surface_at(at.x, at.z)) + EM_HOVER, at.z)

## T334: Ablauf eines Glutgeists.
func _ember_step(i: int, cr: Dictionary, dt: float, ppos: Vector3) -> void:
	cr["rain_t"] = float(cr.get("rain_t", 0.0)) + dt if raining else 0.0
	if float(cr["rain_t"]) >= EM_RAIN_S:
		_extinguish(i, cr)
		return
	var pos: Vector3 = cr["pos"]
	var here := Vector2(pos.x, pos.z)
	var there := Vector2(ppos.x, ppos.z)
	var dist := here.distance_to(there) if is_finite(ppos.x) else 1e9
	if cr["atk"] != &"":
		cr["at"] += dt
		if cr["atk"] == &"windup":
			if is_finite(ppos.x):
				cr["yaw"] = (there - here).angle()
			if cr["at"] >= EM_WINDUP_S:
				var near: bool = dist <= EM_BURST_R and absf(ppos.y - pos.y) < 3.0 and wet_depth(ppos) < EM_WET and not walled(cr, ppos)
				var hurt: bool = near and not fire_blocked(ppos, cr["pos"]) and vitals != null and _hurt(cr, dmg_of(cr, int(CreatureTable.row(&"ember")["angriff"]["schaden"])))
				burst_fire(cr["pos"])
				cr["atk"] = &"strike"
				cr["at"] = 0.0
				cr["cd"] = EM_CD
				attack_struck.emit(i, hurt)
		elif cr["atk"] == &"strike":
			if cr["at"] >= STRIKE_S:
				cr["atk"] = &"recover"
				cr["at"] = 0.0
		elif cr["at"] >= RECOVER_S:
			cr["atk"] = &""
			cr["at"] = 0.0
		return
	cr.erase("prov")
	var home: Vector3 = cr["home"]
	var from_home := Vector2(home.x, home.z).distance_to(here)
	if cr["state"] != &"chase" and cr["state"] != &"return" and dist <= EM_SIGHT:
		cr["state"] = &"chase"
	if cr["state"] == &"chase":
		if dist > EM_LOSE or from_home > EM_REVIER:
			cr["state"] = &"return"
			return
		var ang := (there - here).angle()
		cr["yaw"] = ang
		if dist > EM_STOP:
			var step := minf(EM_SPEED * dt, dist - EM_STOP + 0.2)
			for off in [0.0, 0.6, -0.6, 1.2, -1.2]:
				if _walk(cr, ang + off, step):
					break
			_hover(cr)
		elif cr["cd"] <= 0.0:
			cr["atk"] = &"windup"
			cr["at"] = 0.0
			attack_started.emit(i)
			glowed.emit(i)
		return
	if cr["state"] == &"return":
		var back := Vector2(home.x, home.z) - here
		if back.length() < 0.6:
			cr["state"] = &"rest"
		else:
			cr["yaw"] = back.angle()
			_walk(cr, back.angle(), minf(EM_SPEED * dt, back.length()))
			_hover(cr)

## T334: Der Regen loescht ihn: tot wie erlegt, die Beute faellt.
func _extinguish(i: int, cr: Dictionary) -> void:
	cr["hp"] = 0.0
	cr["state"] = &"dead"
	cr["atk"] = &""
	cr["respawn"] = RESPAWN_S
	cr["rain_t"] = 0.0
	_sync()
	burst(i, cr["pos"])
	hit_landed.emit(i, true, cr["pos"])

## T334: sichtbare Feuerflaeche (Radius EM_BURST_R) fuer EM_FLASH_S.
func burst_fire(at: Vector3) -> void:
	var m := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = EM_BURST_R
	disc.bottom_radius = EM_BURST_R
	disc.height = 0.8
	disc.radial_segments = 48
	disc.cap_top = true
	disc.cap_bottom = false
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 0.45, 0.05, 0.55)
	disc.material = mat
	m.mesh = disc
	add_child(m)
	m.position = Vector3(at.x, at.y - EM_HOVER + 0.4, at.z)
	_em_fx.append({"node": m, "t": EM_FLASH_S})

## T358: mehr Gegner. Zusaetze haengen HINTEN an der bisherigen Liste (Indizes, Varianten und Orte der alten bleiben), je Segment abschaltbar
## (bestehende Welten, siehe World.gegner_alt). Tags EXTRA_X mehr, nachts weitere NIGHT_X obendrauf (nur dann da), nie mehr als SEG_MAX_CREATURES.
const EXTRA_X := 0.6
const NIGHT_X := 0.25
const SEG_MAX_CREATURES := 48     ## gleich creature_sim.MAX_CREATURES (Hub)
const EXTRA_KINDS := [&"", &"runner", &"wolf"]   ## Waechter und Riesen werden nicht vermehrt
const EXTRA_SPAWN_MIN := 80.0     ## Heimat so weit vom Start (kein Revier reicht in die 25 m um den Start)
const EXTRA_REACH := 1800.0       ## ... und hoechstens so weit (in der 10-km-Welt sonst nie zu treffen)
const EXTRA_GAP := 30.0
const NEAR_SHARE := 0.7           ## Anteil "nahe Weg oder Kueste" ueber alle Kreaturen des Segments
const COAST_R := 60.0             ## Kueste: Wasser in so vielen Metern
const ROUTE_R := 40.0             ## Weg: so nah an der Luftlinie Start - Ruine (Wege als Bauwerk gibt es nicht)
## T358: hoechstens CROWD_MAX Gegner gehen im Umkreis CROWD_R auf denselben Spieler los (Koop: +1 je weiterem Spieler, nie mehr als CROWD_COOP_MAX);
## die ueberzaehligen halten Abstand, bis ein Platz frei wird.
const CROWD_R := 15.0
const CROWD_MAX := 3
const CROWD_COOP_MAX := 4
const CROWD_BACK := 3.0           ## m/s beim Zurueckweichen
var _extras: Array[Dictionary] = []   ## die Zusaetze dieses Segments (auch wenn abgeschaltet)

## Nahe Weg (Luftlinie Start - Ruine) oder Kueste?
static func near_way_or_coast(f: HeightField, ru: Ruins, start: Vector2, p: Vector2) -> bool:
	if ru != null:
		for site in ru.sites:
			if Geometry2D.get_closest_point_to_segment(p, start, Vector2(site["pos"].x, site["pos"].z)).distance_to(p) <= ROUTE_R:
				return true
	var d := 10.0
	while d <= COAST_R:
		for k in 16:
			var q := p + Vector2.from_angle(k * TAU / 16.0) * d
			if f.above_water_at(q.x, q.y) < 0.0:
				return true
		d += 10.0
	return false

## Zusaetze erzeugen (nach generate_beasts, vor assign_variants). Gibt ihre Zahl zurueck.
func generate_extra(seed_v: int, start: Vector2) -> int:
	_extras.clear()
	var crabs := list.filter(func(cr): return is_own_spawn(cr)).size()   # T330/T331: eigene Arten, zaehlen nicht zum Bestand (die Zusaetze bleiben wie ohne sie)
	var base := list.size() - crabs
	if base == 0:
		return 0
	var day := mini(roundi(base * (1.0 + EXTRA_X)), SEG_MAX_CREATURES - crabs)
	var night_total := mini(roundi(day * (1.0 + NIGHT_X)), SEG_MAX_CREATURES - crabs)
	# Arten der Tages-Zusaetze im Verhaeltnis des Bestands (je Inseltyp: wo keine Woelfe leben, kommen keine dazu)
	var have := {}
	var sum := 0
	for cr in list:
		var k := kind_of(cr)
		if k in EXTRA_KINDS:
			have[k] = int(have.get(k, 0)) + 1
			sum += 1
	var kinds: Array[StringName] = []
	var want := maxi(day - base, 0)
	var acc := {}
	for n in want:
		var best := &""
		var best_lack := -1e9
		for k: StringName in have:
			var lack: float = float(have[k]) / sum * (n + 1) - int(acc.get(k, 0))
			if lack > best_lack:
				best_lack = lack
				best = k
		acc[best] = int(acc.get(best, 0)) + 1
		kinds.append(best)
	var old_near := 0
	for cr in list.filter(func(c): return not is_own_spawn(c)):
		old_near += int(near_way_or_coast(terrain, ruins, start, Vector2(cr["home"].x, cr["home"].z)))
	var near_day := clampi(roundi(NEAR_SHARE * day) - old_near, 0, want)
	var plan := []   # [Art, nahe?, nur nachts?]
	for n in want:   # gleichmaessig gemischt (nicht erst alle nahen)
		plan.append([kinds[n], (n + 1) * near_day / maxi(want, 1) > n * near_day / maxi(want, 1), false])
	var nights := night_total - day
	var near_night := roundi(NEAR_SHARE * nights)
	for n in nights:
		plan.append([&"", n < near_night, true])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, 358])
	var half: float = terrain.config.size_m * 0.5
	var reach: float = minf(EXTRA_REACH, half * 1.4)
	var sites: Array = ruins.all_sites() if ruins != null else []
	var homes: Array[Vector2] = []
	for cr in list:
		if not is_own_spawn(cr):
			homes.append(Vector2(cr["home"].x, cr["home"].z))
	for e: Array in plan:
		var kind: StringName = e[0]
		var found := false
		var p := Vector2.ZERO
		for t in 1500:
			if t == 600:
				kind = &""   # kein passender Hang / kein Platz im Wolfsring: dann eine Nachtkreatur
			var r := sqrt(rng.randf()) * reach
			if kind == &"wolf":   # Woelfe bleiben in ihrem Ring (T153)
				var band: Array = bands["wolf"]
				r = sqrt(lerpf(band[0] * band[0], band[1] * band[1], rng.randf()))
			p = start + Vector2.from_angle(rng.randf() * TAU) * r
			if absf(p.x) > half - 20.0 or absf(p.y) > half - 20.0 or p.distance_to(start) < EXTRA_SPAWN_MIN:
				continue
			if terrain.above_water_at(p.x, p.y) < 2.0:
				continue
			var slope := slope_deg(terrain, p.x, p.y)
			if (kind == &"runner" and (slope < R_HABITAT_DEG + 2.0 or slope > 38.0)) or (kind != &"runner" and slope > 30.0):
				continue
			var gap: float = EXTRA_GAP if t < 900 else 12.0
			if homes.any(func(h): return h.distance_to(p) < gap):
				continue
			if sites.any(func(s): return Vector2(s["pos"].x, s["pos"].z).distance_to(p) < (40.0 if kind == &"wolf" else 20.0)):
				continue
			if t < 900 and near_way_or_coast(terrain, ruins, start, p) != e[1]:   # die Verteilung weicht zuletzt, die Zahl nicht
				continue
			found = true
			break
		if not found:
			continue
		homes.append(p)
		var home := Vector3(p.x, terrain.plan_height_at(p.x, p.y), p.y)
		var r2 := RandomNumberGenerator.new()
		r2.seed = hash([seed_v, 358, _extras.size()])
		var cr := {"home": home, "pos": home, "yaw": r2.randf() * TAU, "state": &"rest", "t": 2.0, "cd": 0.0, "hp": HP, "rng": r2, "respawn": 0.0, "moved": 0.0,
			"flash": 0.0, "kb": 0.0, "atk": &"", "at": 0.0, "extra": true}
		if kind != &"":
			cr["kind"] = kind
			cr["hp"] = base_hp(kind)
			if kind == &"runner":
				cr.merge({"flat_t": 0.0, "lx": 0.0, "lz": 0.0, "jx": 0.0, "jz": 0.0})
			else:
				cr["scent"] = -1.0
		if e[2]:
			cr["nacht"] = true
		_extras.append(cr)
		list.append(cr)
	_rebuild()
	return _extras.size()

## Zusaetze an- oder abhaengen (bestehende Welten: ab; Hub-Liste ohne Zusaetze: ab).
func use_extras(on: bool) -> void:
	var has: bool = not list.is_empty() and list.back().get("extra", false)
	if on == has or _extras.is_empty():
		return
	if on:
		list.append_array(_extras)
	else:
		list.resize(list.size() - _extras.size())
	_rebuild()

## Hat die Liste des Hubs [Art, Heimat x, z] die Zusaetze? (Sie ist massgeblich: ein Segment von vor T358 bekommt keine.)
func match_density(roster: Array) -> void:
	if roster.is_empty():
		return
	for r in roster:
		if not (r is Array and r.size() >= 3):
			continue
		for cr in _extras:
			if str(r[0]) == hub_kind(cr) and Vector2(float(r[1]) - cr["home"].x, float(r[2]) - cr["home"].z).length() <= ROSTER_R:
				use_extras(true)
				return
	use_extras(false)

## Gleichzeitig aktiv = greift an oder jagt, ohne zu warten (wie T313: Wartende zaehlen nicht).
static func _engaged(cr: Dictionary) -> bool:
	if Dragon.is_dragon(cr):
		return false   # T335: der Boss zaehlt nicht fuer die 3-Angreifer-Grenze
	if is_eagle(cr):
		return false   # T333: zaehlt nicht fuer die 3-Angreifer-Grenze (er ist die meiste Zeit unerreichbar)
	if cr.get("crowd", false) or cr["state"] in [&"dead", &"hidden", &"dormant", &"stun"]:
		return false
	return cr["atk"] != &"" or (cr["state"] == &"chase" and cr.get("role", &"") != &"wait")

## Ein Ueberzaehliger: kein Angriff, weicht aus dem Umkreis zurueck. Der Zustand bleibt (er wartet im Rudel mit).
func _hold_off(cr: Dictionary, dt: float, to_pl: Vector2) -> void:
	cr["atk"] = &""
	if to_pl.length() < CROWD_R + 1.0:
		var ang := atan2(-to_pl.y, -to_pl.x)
		cr["yaw"] = ang + PI   # Blick bleibt beim Spieler
		var yaw: float = cr["yaw"]
		_walk(cr, ang, CROWD_BACK * dt)
		cr["yaw"] = yaw

## Nach dem Schritt: wer ueber der Grenze ist, wird zurueckgenommen (wer schon dran war oder getroffen wurde, bleibt dran); freie Plaetze gehen an die
## naechsten Wartenden. Gleiche Regel wie creature_sim._crowd_limit (Hub), hier fuer einen Spieler.
func _crowd_limit(ppos: Vector3) -> void:
	if not is_finite(ppos.x):
		return
	var dist := func(cr: Dictionary) -> float: return Vector2(cr["pos"].x - ppos.x, cr["pos"].z - ppos.z).length()
	var near := list.filter(func(cr): return _engaged(cr) and dist.call(cr) <= CROWD_R)
	near.sort_custom(func(a, b): return a.get("front", false) if a.get("front", false) != b.get("front", false) else dist.call(a) < dist.call(b))
	for i in near.size():
		var cr: Dictionary = near[i]
		cr["front"] = i < CROWD_MAX
		if i >= CROWD_MAX:
			cr["crowd"] = true
			cr["atk"] = &""
	var used := mini(near.size(), CROWD_MAX)
	var waiting := list.filter(func(cr): return cr.get("crowd", false))
	waiting.sort_custom(func(a, b): return dist.call(a) < dist.call(b))
	for cr: Dictionary in waiting:
		var d: float = dist.call(cr)
		if cr["state"] in [&"dead", &"hidden"] or d > 2.0 * CROWD_R:
			cr.erase("crowd")
		elif d > CROWD_R + 2.0 or used < CROWD_MAX:
			used += int(d <= CROWD_R + 2.0)
			cr.erase("crowd")

## T133: Daten fuer den Hub (creature_init): je Kreatur Heimat, Startpunkt, Blick und ein Begehbarkeitsraster (19 x 19 Zellen a 2 m um die Heimat: Land ueber Wasser,
## ebenes Gelaende, nicht in Ruinenmauern). Der Hub kennt kein Gelaende und bewegt die Kreaturen darauf.
const GRID_N := 19
const GRID_CELL := 2.0

func export_for_hub() -> Array:
	var out := []
	for cr in list:
		var home: Vector3 = cr["home"]
		var pos: Vector3 = cr["pos"]
		var big := is_guard(cr) or is_wolf(cr) or is_giant(cr)
		var e := {"hx": snappedf(home.x, 0.01), "hz": snappedf(home.z, 0.01), "x": snappedf(pos.x, 0.01), "z": snappedf(pos.z, 0.01), "yaw": snappedf(float(cr["yaw"]), 0.001), "grid": _walk_grid(home, is_runner(cr), GRID_NG if big else GRID_N, is_giant(cr), is_crab(cr))}
		if is_wolf(cr) or is_giant(cr):
			e["kind"] = str(kind_of(cr))
		if is_eagle(cr):
			e["kind"] = "eagle"
		if is_ember(cr):
			e["kind"] = "ember"
		if Dragon.is_dragon(cr):
			e["kind"] = "dragon"
		if is_lizard(cr):
			e["kind"] = "lizard"
			e["shore"] = str(cr["shore"])   # T332: der Hub kennt kein Gelaende
		if cr.has("pid"):
			e["pid"] = int(cr["pid"])   # T331: Rudel
		if int(cr.get("var", 1)) != 1:
			e["var"] = int(cr["var"])   # T154: Variante (der Hub rechnet die Leben damit)
		if is_runner(cr):
			e["kind"] = "runner"
		if is_crab(cr):
			e["kind"] = "crab"
		if cr.get("nacht", false):
			e["nacht"] = true   # T358: nur nachts da
		if is_guard(cr):   # T151: Ruine und ob sie schon wach sind (der Hub speichert keine Kreaturen; nach seinem Neustart kommt der Stand von hier)
			var g: Dictionary = guard_groups[cr["site"]]
			e["kind"] = "guard"
			e["site"] = str(cr["site"])
			e["gx"] = snappedf(float(g["gx"]), 0.01)
			e["gz"] = snappedf(float(g["gz"]), 0.01)
			e["awake"] = bool(g["awake"])
		out.append(e)
	return out

func _walk_grid(home: Vector3, runner: bool = false, n: int = GRID_N, wade: bool = false, crab: bool = false) -> String:
	var s := ""
	var hs := terrain.height_patch(Vector2(home.x, home.z), n, GRID_CELL)   # T363
	var m := n + 2
	var near: Array[Dictionary] = ruins.sites_near(Vector2(home.x, home.z), n * GRID_CELL * 0.75 + 10.0) if ruins != null else ([] as Array[Dictionary])
	for cz in n:
		for cx in n:
			var x := home.x + (float(cx) + 0.5 - n / 2.0) * GRID_CELL
			var z := home.z + (float(cz) + 0.5 - n / 2.0) * GRID_CELL
			var k := (cz + 1) * m + cx + 1
			var h := hs[k]
			var ok := wade or ((h - terrain.water_level if terrain.lazy else terrain.above_water_at(x, z)) >= 0.5 and not terrain.in_big_lake(x, z))   # T153: der Riese geht durch Wasser
			if ok and crab:
				ok = (h - terrain.water_level if terrain.lazy else terrain.above_water_at(x, z)) <= CRAB_BEACH_H   # T330: die Krabbe bleibt am Strand
			if ok:
				for d: int in [1, -1, m, -m]:
					if absf(hs[k + d] - h) > GRID_CELL * 1.0:
						ok = false   # steiler als 45 Grad
						break
			if ok and not near.is_empty():
				var q := ruins.push_out(Vector2(x, z), h, BODY_R, 1.0, 0.3, near)
				ok = q.distance_to(Vector2(x, z)) < 0.01
			# T150: beim Steinlaeufer bedeutet "2" begehbar und geneigt (>= R_FLAT_DEG), "1" begehbar und eben
			s += ("2" if runner and ok and slope_deg(terrain, x, z) >= R_FLAT_DEG else "1") if ok else "0"
	return s

## T234: Der Index ist keine Identitaet. Der Hub schickt zu jedem Stand (full) je Index [Art, Heimat x, Heimat z]; hier wird jedes Hub-Tier dem lokalen zugeordnet,
## das gleiche Art und die naechste Heimat (<= ROSTER_R m) hat. Ohne roster (aelterer Hub) und bei gleicher Liste gilt der Index.
const ROSTER_R := 5.0
const ORPHAN_S := 2.0   ## T242: lokales Tier ohne Hub-Gegenstueck wird nach so vielen Sekunden ausgeblendet
var _roster: Array = []   ## zuletzt gesetzte Hub-Identitaeten (fuer die Logzeile)
var unmatched_count := 0   ## T242: Hub-Eintraege ohne lokales Tier (Pruefstand zaehlt)
var unmatched_log: Array = []
var orphans_hidden := 0
var _unmatched_ms := {}
var _h2l: Array = []   ## Hub-Index -> lokaler Index (-1: kein Tier dazu); leer = Identitaet
var _l2h: Array = []

static func hub_kind(cr: Dictionary) -> String:
	return "runner" if is_runner(cr) else ("guard" if is_guard(cr) else str(kind_of(cr)))

func set_roster(roster: Array) -> void:
	_h2l = []
	_l2h = []
	_roster = roster.duplicate()
	for cr in list:   # T242: neue Zuordnung - ausgeblendete Waisen zurueck (der volle Stand setzt danach die richtigen Zustaende)
		cr.erase("orphan")
		if cr.get("orphan_hid", false):
			cr.erase("orphan_hid")
			cr["state"] = &"rest"
	if roster.is_empty():
		return
	var used := {}
	var ident := roster.size() == list.size()
	var map := []
	for h in roster.size():
		var r: Array = roster[h]
		var best := -1
		var bd := ROSTER_R
		for l in list.size():
			if used.has(l) or hub_kind(list[l]) != str(r[0]):
				continue
			var home: Vector3 = list[l]["home"]
			var d := Vector2(home.x - float(r[1]), home.z - float(r[2])).length()
			if d <= bd:
				best = l
				bd = d
		if best >= 0:
			used[best] = true
		if best != h:
			ident = false
		map.append(best)
	if ident:
		return
	_h2l = map
	_l2h.resize(list.size())
	_l2h.fill(-1)
	for h in map.size():
		if int(map[h]) >= 0:
			_l2h[int(map[h])] = h

func local_of(hi: int) -> int:
	if _h2l.is_empty():
		return hi
	return int(_h2l[hi]) if hi >= 0 and hi < _h2l.size() else -1

func hub_of(li: int) -> int:
	if _l2h.is_empty():
		return li
	return int(_l2h[li]) if li >= 0 and li < _l2h.size() else -1

## T133: Stand vom Hub: Eintraege [i, x, z, yaw, state, atk, hp]. `full`: alle sofort an die Stelle setzen (Beitritt, Wiederverbinden); sonst gleiten.
## roster (T234): Identitaet je Hub-Index, siehe set_roster; gesetzt nur bei full.
func apply_hub(entries: Array, full: bool = false, roster: Array = []) -> void:
	if full and not roster.is_empty():
		set_roster(roster)
	for e in entries:
		var i := local_of(int(e[0]))
		if i < 0 or i >= list.size():
			_note_unmatched(int(e[0]), e)   # T242: nicht mehr stillschweigend ueberspringen
			continue
		var cr := list[i]
		var st := StringName(str(e[4]))
		var atk := StringName(str(e[5]))
		cr["tx"] = float(e[1])
		cr["tz"] = float(e[2])
		cr["yaw"] = float(e[3])
		if Dragon.is_dragon(cr) and e.size() >= 12:   # T335: Hoehe und Strahl
			cr["ta"] = float(e[7])
			if full:
				cr["alt"] = cr["ta"]
			cr["beam"] = [float(e[8]), float(e[9]), float(e[10]), float(e[11])]
		elif is_eagle(cr) and e.size() >= 8:   # T333: Hoehe ueber Grund
			cr["ta"] = float(e[7])
			if full:
				cr["alt"] = cr["ta"]
		if e.size() >= 9 and atk == &"throw":   # T161: Ziel des Felswurfs
			cr["thx"] = float(e[7])
			cr["thz"] = float(e[8])
		elif e.size() >= 9 and not Dragon.is_dragon(cr):   # T150: Landepunkt des Sprungs
			cr["lx"] = float(e[7])
			cr["lz"] = float(e[8])
		if atk != cr["atk"]:
			cr["at"] = 0.0
			if is_runner(cr) and atk == &"jump":
				cr["jx"] = float(e[9]) if e.size() >= 11 else cr["pos"].x   # Startpunkt vom Hub (gleich fuer alle Clients)
				cr["jz"] = float(e[10]) if e.size() >= 11 else cr["pos"].z
			if atk == &"windup":
				attack_started.emit(i)
				if is_eagle(cr):
					screeched.emit(i)
				if is_ember(cr) or Dragon.is_dragon(cr):
					glowed.emit(i)
			elif atk == &"strike" and Time.get_ticks_msec() - int(_dmg_ts.get(i, -10000)) > 400:
				_strike_pending[i] = 0.0
		cr["state"] = st
		cr["atk"] = atk
		cr["hp"] = float(e[6])   # T152: Leben mit Kommazahl (Pfeile)
		if st in [&"rest", &"patrol", &"idle", &"dormant", &"hidden", &"dead"]:   # T314: der Hub skaliert das Leben in der Begegnung mit der Spielerzahl -
			cr.erase("hp_top")                                                     # der Balken rechnet mit dem hoechsten Stand dieser Begegnung
		else:
			cr["hp_top"] = maxf(float(cr.get("hp_top", 0.0)), float(cr["hp"]))
		if is_guard(cr) and st != &"dormant":
			guard_groups[cr["site"]]["awake"] = true   # faellt der Hub weg, rechnet die lokale KI mit dem richtigen Stand weiter
		if full or st == &"dead":
			cr["pos"] = Vector3(float(e[1]), terrain.height_at(float(e[1]), float(e[2])), float(e[2]))
	_sync()

## T242: Hub-Eintrag ohne lokales Gegenstueck: Logzeile (hi, Art, Heimat, Abstand zum naechsten lokalen Tier derselben Art) und Neuaufbau anfordern.
func _note_unmatched(hi: int, e: Array) -> void:
	unmatched_count += 1
	var now := Time.get_ticks_msec()
	if now - int(_unmatched_ms.get(hi, -100000)) < 5000:
		return   # gezaehlt, aber die Logzeile je Hub-Index nur alle 5 s (der Hub schickt mit 10 Hz)
	_unmatched_ms[hi] = now
	var kind := "?"
	var hx := NAN
	var hz := NAN
	if hi >= 0 and hi < _roster.size():
		kind = str(_roster[hi][0])
		hx = float(_roster[hi][1])
		hz = float(_roster[hi][2])
	var best := INF
	for cr in list:
		if hub_kind(cr) == kind and is_finite(hx):
			best = minf(best, Vector2((cr["home"] as Vector3).x - hx, (cr["home"] as Vector3).z - hz).length())
	var line := "Kreatur ohne Gegenstueck: hi=%d Art=%s Heimat=(%.0f, %.0f) Abstand zum naechsten lokalen Tier %s - Zuordnung wird neu aufgebaut" % [hi, kind, hx, hz, ("%.1f m" % best) if is_finite(best) else "-"]
	print(line)
	if unmatched_log.size() < 40:
		unmatched_log.append(line)
	roster_lost.emit(line)

## T242: Treffer auf ein Tier, das der Hub als tot fuehrt: lokal ebenfalls tot (zwei Wahrheiten beenden), 0 Schaden.
func on_hub_already_dead(hi: int) -> void:
	var i := local_of(hi)
	print("Treffer auf totes Tier hi=%d (lokal %d): bereits tot, 0 Schaden" % [hi, i])
	if i < 0 or i >= list.size():
		return
	var cr := list[i]
	if cr["state"] != &"dead":
		cr["state"] = &"dead"
		cr["atk"] = &""
		cr["hp"] = 0.0
		_sync()

## T133: Treffer-Ergebnis vom Hub (an alle in der Naehe): HP uebernehmen, Aufblitzen und Klang.
func on_hub_hit(i: int, hp: float, killed: bool, x: float, z: float, ducked: bool = false) -> void:
	i = local_of(i)   # T234
	if i < 0 or i >= list.size():
		return
	var cr := list[i]
	if ducked:   # T150: ausgewichen, nichts passiert; T161: Seitschritt an die Stelle vom Hub (gleich fuer alle Clients)
		cr["flash"] = 0.0
		cr["tx"] = x
		cr["tz"] = z
		cr["dodges"] = int(cr.get("dodges", 0)) + 1
		dodged.emit(i)
		return
	cr["hp"] = hp
	cr["flash"] = FLASH_S
	if killed:
		cr["state"] = &"dead"
		cr["atk"] = &""
		if terrain != null:
			burst(i, Vector3(x, terrain.height_at(x, z), z))   # T165: aus der Todesmeldung des Hubs (killed + Stelle), keine neue Nachricht
	else:
		cr["state"] = &"stun"
		cr["atk"] = &""
	cr["tx"] = x
	cr["tz"] = z
	_sync()
	_update_bars(_ppos)
	hit_landed.emit(i, killed, Vector3(x, terrain.height_at(x, z), z))

## T133: Der Hub meldet: Kreatur i hat MICH getroffen. Herz abziehen (Licht und Lebenspunkte kennt nur der Client).
func on_hub_damage(i: int, ppos: Vector3, rock: bool = false) -> void:
	i = local_of(i)   # T234
	_strike_pending.erase(i)
	_dmg_ts[i] = Time.get_ticks_msec()
	var fire: bool = i >= 0 and i < list.size() and (is_ember(list[i]) or Dragon.is_dragon(list[i]))
	var blocked := i >= 0 and i < list.size() and not is_ember(list[i]) and shield_blocks(shield_up, player_yaw, ppos, list[i]["pos"], shield_half)   # T149: die Entscheidung liegt beim Hub; das hier faengt nur eine Meldung ab, die vor dem Heben unterwegs war
	var amount := 1
	if i >= 0 and i < list.size():
		match kind_of(list[i]):
			&"runner":
				amount = R_DAMAGE
			&"guard":
				amount = G_DAMAGE
			&"wolf", &"frostwolf", &"alpha":
				amount = W_DAMAGE
			&"lizard":
				amount = int(CreatureTable.row(&"lizard")["angriff"]["schaden"])
			&"eagle":
				amount = int(CreatureTable.row(&"eagle")["angriff"]["schaden"])
				if not blocked and player != null and player.get("gliding") == true:
					player.glide_hit(EA_GLIDE_S)   # T333
			&"ember":
				amount = int(CreatureTable.row(&"ember")["angriff"]["schaden"])
			&"giant":
				amount = GI_DAMAGE
			&"dragon":
				amount = Dragon.HEARTS
		if is_giant(list[i]):
			blocked = false   # T153: Flaechenschlag, das Schild hilft nicht
			if rock:
				amount = TH_DAMAGE   # T161: Felswurf
		amount = dmg_of(list[i], amount)   # T154: Variante
	if fire:
		blocked = fire_blocked(ppos, list[i]["pos"])   # T325: Feuer haelt nur der Feuerschild
	var lit := _in_light(Vector2(ppos.x, ppos.z)) and not (i >= 0 and i < list.size() and is_giant(list[i]))   # der Riese meidet kein Licht (wie lokal)
	var hurt: bool = vitals != null and not blocked and not lit and _hurt(list[i] if i >= 0 and i < list.size() else {}, amount)
	attack_struck.emit(i, hurt)

## T149: Blockt das Schild den Schlag einer Kreatur an `cpos`? Nur mit Schild oben und nur im Kegel vor dem Spieler (Blick = -Z, um yaw gedreht).
## T325: Feuer (Glutgeist, Drache, Glut-Praegung) von `cpos` haelt der Feuerschild im Kegel.
func fire_blocked(ppos: Vector3, cpos: Vector3) -> bool:
	return fire_shield and shield_blocks(shield_up, player_yaw, ppos, cpos, shield_half)

static func shield_blocks(up: bool, yaw: float, ppos: Vector3, cpos: Vector3, half_deg: float = SHIELD_HALF_DEG) -> bool:
	if not up:
		return false
	var d := Vector2(cpos.x - ppos.x, cpos.z - ppos.z)
	if d.length() < 0.001:
		return true
	var f := Vector2(-sin(yaw), -cos(yaw))
	return d.normalized().dot(f) >= cos(deg_to_rad(half_deg))

func alive_count() -> int:
	var c := 0
	for cr in list:
		if cr["state"] != &"dead":
			c += 1
	return c

# ---------------------------------------------------------------- Bewegung

func _in_light(p: Vector2) -> bool:
	for s in _sources:
		if Vector2(s["pos"].x - p.x, s["pos"].z - p.y).length() < s["r"]:
			return true
	return false

## Schritt von `from` nach `to` (xz): Revier, Licht, Wasser, Waende, Ruinenmauern, Staemme. Gibt die Zielposition oder (INF, INF).
func _try_step(cr: Dictionary, to: Vector2, extra: float = 0.0) -> Vector2:
	var from: Vector3 = cr["pos"]
	if is_ember(cr):
		from.y = terrain.height_at(from.x, from.z)   # T334: er schwebt - Steigung und Module rechnen vom Boden
	var home: Vector3 = cr["home"]
	var p := to
	cr["walled"] = false
	if builder != null:
		p = _sweep(Vector2(from.x, from.z), p, from.y, body_r(cr))   # T223: feste Module mit dem Koerperradius, in Teilschritten (kein Durchtunneln)
		cr["walled"] = p.distance_to(to) > 1e-4   # an einem Modul geglitten
	if ruins != null:
		p = ruins.push_out(p, from.y, BODY_R, 1.0, 0.3)
	if vegetation != null:
		p = vegetation.push_out(p, BODY_R)
	var off := p - Vector2(home.x, home.z)
	var rr := revier_r(cr) + extra   # T313: Flankierer duerfen um ihren Ring ueber den Rand (wie der Angreifer mit seiner Reichweite)
	if off.length() > rr:
		p = Vector2(home.x, home.z) + off.normalized() * rr   # am Rand des Reviers entlang gleiten
	if not is_guard(cr) and not is_giant(cr) and _in_light(p) and not _in_light(Vector2(from.x, from.z)):
		return Vector2(INF, INF)   # nicht ins Licht hinein (T151: Waechter meiden kein Licht)
	var h := terrain.height_at(p.x, p.y)
	var d := Vector2(p.x - from.x, p.y - from.z).length()
	if is_giant(cr):   # T153: der Riese geht durch Wasser und steigt steiler (2:1)
		if absf(h - from.y) > maxf(d, 0.05) * 2.0 + 0.05:
			return Vector2(INF, INF)
		return p
	if is_crab(cr) and terrain.above_water_at(p.x, p.y) > CRAB_BEACH_H and h > from.y:
		return Vector2(INF, INF)   # T330: nicht vom Strand hinauf
	if terrain.above_water_at(p.x, p.y) < 0.5 or absf(h - from.y) > maxf(d, 0.05) * 1.0 + 0.05 or (terrain.in_big_lake(p.x, p.y) and not terrain.in_big_lake(from.x, from.z)):
		return Vector2(INF, INF)
	return p

## Revierradius um die Heimat (Waechter: um ihren Posten; die Leine der Gruppe zaehlt ab der Ruinenmitte, siehe _guard_step).
static func revier_r(cr: Dictionary) -> float:
	return float(CreatureTable.row(kind_of(cr))["revier"])   # T425: aus der Tabelle (Nachtkreatur 18, Steinlaeufer 25, Waechter 40, Wolf 40, Riese 40)

## T223: Koerperradius gegen Module (Waechter und Riese sind groesser gezeichnet).
static func body_r(cr: Dictionary) -> float:
	match kind_of(cr):
		&"guard":
			return BODY_R * G_SCALE
		&"giant":
			return BODY_R * GI_SCALE
		&"alpha":
			return BODY_R * ALPHA_SCALE
		&"eagle":
			return 0.0   # T333: in der Luft, stoesst keinen an
	return BODY_R

const SWEEP_STEP := 0.15          ## T223: Teilschritt gegen Module (kleiner als jeder Koerperradius: kein Sprung durch eine Wand)
const MIN_PROGRESS := 0.1         ## T223: weniger Anteil des Schritts geschafft = versperrt (Streifen dreht ab, Verfolgen probiert die naechste Richtung)

## T223: von a nach b in Teilschritten, jeder aus den Modulen geschoben (gleitet an Waenden entlang).
func _sweep(a: Vector2, b: Vector2, y: float, r: float) -> Vector2:
	var d := b - a
	var n := maxi(1, ceili(d.length() / SWEEP_STEP))
	var q := a
	for k in n:
		q = builder.creature_push(q + d / float(n), y, r)
	return q

const PLAN_S := 0.5               ## T223: Weg um Module hoechstens so oft neu planen (oder wenn das Ziel > PLAN_MOVE weiterzieht)
const PLAN_NONE_S := 2.0          ## ... kein Weg gefunden (geschlossenes Haus): erst nach so langer Zeit wieder
const PLAN_MOVE := 1.0
const PATH_REACHED := 0.35
const PATH_LOOK := 8              ## Wegpunkte voraus, die auf freie Linie geprueft werden (Abkuerzen)

## T223: Richtung fuer einen Schritt zum Ziel `goal`. Linie zum Ziel frei (um den Koerperradius): unveraendert. Sonst ein Weg um die Module herum
## (Builder.creature_grid_path, A* auf 0,5-m-Raster): zum weitesten Wegpunkt mit freier Linie. Kein Weg (geschlossenes Haus): geradeaus aufs Ziel -
## creature_push laesst sie an der Wand entlang bis zur naechsten Stelle gleiten, dort bleibt sie stehen (cr.stuck: kein Ausweichen nach links und rechts).
func _steer(cr: Dictionary, ang: float, goal: Vector2) -> float:
	var pos: Vector3 = cr["pos"]
	var here := Vector2(pos.x, pos.z)
	var r := body_r(cr)
	cr["stuck"] = false
	if not builder.creature_line_blocked(here, goal, pos.y, r * 0.9):
		cr.erase("path")
		return ang
	var path: PackedVector2Array = cr.get("path", PackedVector2Array())
	var pg: Vector2 = cr.get("path_goal", Vector2(INF, INF))
	if (path.is_empty() or pg.distance_to(goal) > PLAN_MOVE) and clock >= float(cr.get("plan_at", -1.0)):
		path = builder.creature_grid_path(here, goal, pos.y, r)
		cr["path_goal"] = goal
		cr["plan_at"] = clock + (PLAN_S if not path.is_empty() else PLAN_NONE_S)
	while path.size() > 1 and (here.distance_to(path[0]) < PATH_REACHED or (path[0] - here).dot(path[1] - path[0]) < 0.0):
		path.remove_at(0)   # erreicht oder schon vorbei
	cr["path"] = path
	if path.is_empty():
		cr["stuck"] = true
		return ang
	var tgt := path[0]
	var rl := (r - Builder.CR_PLAN_SLACK) * 0.9   # Wegpunkte liegen mit dem Planradius an der Wand
	for k in range(mini(path.size(), PATH_LOOK) - 1, 0, -1):
		if not builder.creature_line_blocked(here, path[k], pos.y, rl):
			tgt = path[k]
			break
	return (tgt - here).angle()

## T223: Steht zwischen der Kreatur und `p` eine feste Wand (Wand, Turm, Tuerblatt zu, Fenster)? Dann trifft kein Schlag.
## Begehbare Module (Boden, Treppe) zaehlen nicht: wer darauf steht, ist nicht dahinter.
func walled(cr: Dictionary, p: Vector3) -> bool:
	if builder == null or not is_finite(p.x):
		return false
	var a: Vector3 = cr["pos"]
	return builder.creature_line_blocked(Vector2(a.x, a.z), Vector2(p.x, p.z), a.y, 0.0, true)

func _walk(cr: Dictionary, ang: float, dist: float, goal := Vector2(INF, INF), extra: float = 0.0) -> bool:
	if float(cr.get("slow", 0.0)) > 0.0:
		dist *= Veredelung.SLOW_X   # T325: Frostsehne
	dist *= IslandEnemies.speed_factor(cr.get("isle", &"heimat"))   # T306: Tempo des Inseltyps (alle Gangarten, wie im Hub)
	var pos: Vector3 = cr["pos"]
	if goal.x != INF and builder != null:
		ang = _steer(cr, ang, goal)
	var q := _try_step(cr, Vector2(pos.x + cos(ang) * dist, pos.z + sin(ang) * dist), extra)
	if q.x == INF:
		return false
	if cr["walled"] and dist > 1e-4 and Vector2(q.x - pos.x, q.y - pos.z).length() < dist * MIN_PROGRESS and not (goal.x != INF and cr.get("stuck", false)):
		return false   # T223: an der Wand festgelaufen (ohne Weg zum Ziel bleibt sie an der naechsten Stelle stehen)
	cr["moved"] += Vector2(q.x - pos.x, q.y - pos.z).length()
	cr["pos"] = Vector3(q.x, terrain.height_at(q.x, q.y), q.y)
	cr["yaw"] = ang
	return true

## Zeit fortschreiben. `ppos` = Fusspunkt des Spielers (INF = kein Spieler), `sources` = Lichtquellen [{pos, r}].
func advance(dt: float, ppos: Vector3, sources: Array = []) -> void:
	effects_step(dt)
	_sources = sources
	_ppos_prev = _ppos
	_ppos = ppos
	fx_step(dt)
	for f: Dictionary in _em_fx.duplicate():   # T334
		f["t"] -= dt
		if f["t"] <= 0.0:
			(f["node"] as Node).queue_free()
			_em_fx.erase(f)
	_isle_fx_step(dt, ppos)   # T306
	if hub_mode:
		_advance_hub(dt, ppos)
		return
	var is_night := night >= NIGHT_ACTIVE
	clock += dt
	_groups_tick(dt, ppos)
	_pack_dt = dt
	_packs_tick(ppos)   # T313
	var deep := player_deep(ppos)
	var src_all := sources
	var src_night := sources.duplicate()
	for e in incense:
		if clock < float(e["until"]):
			src_night.append({"pos": e["pos"], "r": INCENSE_R})
	for cr in list:
		if is_crab(cr):
			cr["face"] = cr["yaw"]   # T330: Blick vor diesem Schritt (die Drehrate wird am Ende begrenzt)
	for cr in list:
		_sources = src_night if kind_of(cr) == &"" else src_all   # T166: Raeucherwerk wirkt nur auf Nachtkreaturen
		var c_spec := IslandEnemies.spec(cr.get("isle", &"heimat"))   # T306: Nord auch tagsueber wach (rechnet wie nachts), Mischwald lauert
		var c_night := is_night or c_spec == &"frost"
		cr["flash"] = maxf(float(cr["flash"]) - dt, 0.0)
		if cr["state"] == &"dead":
			if Dragon.is_dragon(cr):
				continue   # T510: besiegt bleibt besiegt, auch ohne Laden oder Inselwechsel
			cr["respawn"] -= dt
			if cr["respawn"] <= 0.0:
				_revive(cr)
			continue
		if cr.get("nacht", false):   # T358: nur nachts da (wie die Woelfe tags verborgen)
			if not is_night:
				_hide_wolf(cr)
				continue
			if cr["state"] == &"hidden":
				cr["state"] = &"rest"
				cr["t"] = 1.0
		var pos: Vector3 = cr["pos"]
		var rw := CreatureTable.row(kind_of(cr))   # T425: Zahlen der Art (Nachtkreatur-Ablauf; fuer &"" identisch zu den alten Konstanten)
		cr["cd"] = maxf(cr["cd"] - dt, 0.0)
		var to_pl := Vector2(ppos.x - pos.x, ppos.z - pos.z)
		var dist := to_pl.length() if is_finite(ppos.x) else 1e9
		_regen(cr, dt)   # T312
		if cr.get("crowd", false) and not (is_night_wolf(cr) and not is_night):
			_hold_off(cr, dt, to_pl)   # T358
			continue
		_seek_check(cr)   # T312: im vorigen Schritt verloren -> zur letzten Sichtung
		if _flee_step(cr, dt, ppos, dist, c_night):   # T312
			continue
		if is_guard(cr):
			_guard_step(i_of(cr), cr, dt, ppos)   # T151 (vor dem Lichtausweichen: Waechter meiden kein Licht)
			continue
		if is_giant(cr):
			_giant_step(i_of(cr), cr, dt, ppos, dist, to_pl)   # T153: meidet auch kein Licht
			continue
		if is_night_wolf(cr) and not c_night:
			_hide_wolf(cr)   # T153: tags verborgen
			continue
		if Dragon.is_dragon(cr):
			_dragon_step(i_of(cr), cr, dt, ppos)   # T335
			continue
		if is_ember(cr) and cr["state"] != &"stun":
			_ember_step(i_of(cr), cr, dt, ppos)   # T334
			continue
		if is_eagle(cr):
			_eagle_step(i_of(cr), cr, dt, ppos)   # T333
			continue
		if is_lizard(cr) and cr["state"] != &"stun":
			_lizard_step(i_of(cr), cr, dt, ppos)   # T332 (vor dem Licht-Ausweichen: sie scheut kein Feuer)
			continue
		# aus dem Licht weichen (hat Vorrang vor allem)
		var here := Vector2(pos.x, pos.z)
		if _in_light(here):
			var best := Vector2.ZERO
			for s in _sources:
				var away := here - Vector2(s["pos"].x, s["pos"].z)
				if away.length() < s["r"]:
					best += away.normalized() if away.length() > 0.01 else Vector2.RIGHT
			if best != Vector2.ZERO:
				var lq := Vector2(pos.x + best.normalized().x * 3.0 * dt, pos.z + best.normalized().y * 3.0 * dt)
				if builder != null:
					lq = _sweep(here, lq, pos.y, body_r(cr))   # T223
				cr["pos"] = Vector3(lq.x, terrain.height_at(lq.x, lq.y), lq.y)
				cr["state"] = &"rest"
				cr["t"] = 0.5
				cr["atk"] = &""
				continue
		if cr["state"] == &"stun":
			cr["t"] -= dt
			if cr["t"] <= 0.0:
				cr["state"] = &"rest"
				cr["t"] = 1.0
			continue
		if is_runner(cr):
			_runner_step(i_of(cr), cr, dt, ppos, c_night, dist, to_pl)   # T150
			continue
		if is_wolf(cr):
			_wolf_step(i_of(cr), cr, dt, ppos, dist, to_pl, deep)   # T153
			_howl_check(i_of(cr), cr)   # T331
			continue
		if cr["atk"] != &"":
			_attack_step(i_of(cr), cr, dt, ppos)
			continue
		var sight: float = rw["sicht"]["nacht"] if c_night else (IslandEnemies.LAUERN_SIGHT_DAY if c_spec == &"lauern" else rw["sicht"]["tag"])
		var chasing: bool = cr["state"] == &"chase"
		if dist < sight or (chasing and dist < float(rw["verlust"])):
			if cr["state"] != &"chase":
				cr["state"] = &"chase"
			var ang := atan2(to_pl.y, to_pl.x)
			cr["yaw"] = ang
			var spd: float = rw["tempo"]["jagd_nacht"] if c_night else rw["tempo"]["jagd_tag"]
			var reach_r: float = rw["angriff"]["reichweite"]
			if _flank(cr, dt, ppos, spd, reach_r) or _circle(i_of(cr), cr, dt, ppos, spd, reach_r):   # T313 / T311
				pass
			elif dist > reach_r * 0.9:
				var arc := _arc(i_of(cr), cr, dist)   # T311
				for off in [0.0, 0.7, -0.7, 1.4, -1.4]:
					if _walk(cr, ang + arc + off, spd * dt, Vector2(ppos.x, ppos.z)):
						break
			elif cr["cd"] <= 0.0 and vitals != null and not _in_light(Vector2(ppos.x, ppos.z)):
				cr["atk"] = &"windup"   # T100: erst Ausholen, der Treffer kommt am Ende
				cr["at"] = 0.0
				attack_started.emit(i_of(cr))
			_prov_seen(cr, ppos)   # T224: sieht ihn - normale Verfolgung, merkt sich die Stelle
			continue
		if _prov_step(cr, dt, rw["tempo"]["jagd_nacht"] if c_night else rw["tempo"]["jagd_tag"]):
			continue
		chasing = cr["state"] == &"chase"
		if chasing:
			cr["state"] = &"rest"
			cr["t"] = 1.5
			_end_encounter(cr)   # T311
		# Streifen / Ruhen
		cr["t"] -= dt
		var rng: RandomNumberGenerator = cr["rng"]
		if cr["t"] <= 0.0:
			if cr["state"] == &"patrol":
				cr["state"] = &"rest"
				cr["t"] = (1.0 + rng.randf() * 2.0) if c_night else (6.0 + rng.randf() * 6.0)
			else:
				cr["state"] = &"patrol"
				cr["t"] = 2.0 + rng.randf() * 3.0
				var home: Vector3 = cr["home"]
				var off_home := here - Vector2(home.x, home.z)
				cr["yaw"] = atan2(-off_home.y, -off_home.x) if off_home.length() > float(rw["revier"]) * 0.8 else rng.randf() * TAU
		if cr["state"] == &"patrol":
			var sp: float = rw["tempo"]["streifen_nacht"] if c_night else rw["tempo"]["streifen_tag"]
			if not _walk(cr, cr["yaw"], sp * dt):
				cr["yaw"] += 1.9
	_sources = src_all
	_crab_turn(dt, ppos)   # T330
	_crowd_limit(ppos)   # T358
	_sync()
	_update_bars(ppos)

## T330: Die Krabbe dreht sich hoechstens CRAB_TURN: beim Jagen, Angreifen und benommen zum Spieler, sonst dahin, wohin der Schritt sie gedreht haette.
func _crab_turn(dt: float, ppos: Vector3) -> void:
	for cr in list:
		if not is_crab(cr) or not cr.has("face") or cr["state"] == &"dead":
			continue
		var want: float = cr["yaw"]
		var pos: Vector3 = cr["pos"]
		if is_finite(ppos.x) and (cr["state"] in [&"chase", &"stun"] or cr["atk"] != &""):
			want = Vector2(ppos.x - pos.x, ppos.z - pos.z).angle()
		var from: float = cr["face"]
		cr["yaw"] = from + clampf(angle_difference(from, want), -CRAB_TURN * dt, CRAB_TURN * dt)

## T331: Entdeckt der Leitwolf den Spieler (er jagt), heult er einmal und ruft sein Rudel im Umkreis HOWL_R.
func _howl_check(i: int, cr: Dictionary) -> void:
	if kind_of(cr) != &"alpha":
		return
	if cr["state"] != &"chase":
		if cr["state"] in [&"rest", &"patrol", &"return"]:
			cr.erase("howled")
		return
	if cr.get("howled", false):
		return
	cr["howled"] = true
	howled.emit(i)
	if hub_mode:
		return
	var here: Vector3 = cr["pos"]
	for o in list:
		if o != cr and is_frost(o) and o.get("pid", -1) == cr.get("pid", -2) and o["state"] in [&"rest", &"patrol", &"return", &"chase"]:
			var at: Vector3 = o["pos"]
			if Vector2(at.x - here.x, at.z - here.z).length() <= HOWL_R:
				o["called"] = true
				o["state"] = &"chase"

## T331: Der Leitwolf ist gefallen - sein Rudel flieht PACK_FLEE_S lang.
func _pack_flee(alpha: Dictionary, from: Vector3) -> void:
	for o in list:
		if is_frost(o) and o != alpha and o.get("pid", -1) == alpha.get("pid", -2) and o["state"] != &"dead":
			_start_flee(o, from)
			o["flee"] = PACK_FLEE_S
			o.erase("called")

## T166: Raeucherwerk an `pos` angezuendet (beim Setzen): wirkt INCENSE_S s.
func add_incense(pos: Vector3) -> void:
	incense.append({"pos": pos, "until": clock + INCENSE_S})

## T153: steht der Spieler in Wasser von mindestens W_DEEP m Tiefe? (Spur des Wolfs verwischt)
## T306: Schaden am Spieler mit der Spezialisierung des Inseltyps: Frost bremst, Gift/Glut legen ein Extra-Viertel nach (einmal, ein neuer Treffer setzt
## die Frist neu). Nur wenn der Treffer zaehlt (nicht im Unverwundbar-Fenster, nicht geblockt).
func _hurt(cr: Dictionary, amount: int) -> bool:
	if vitals == null or not vitals.damage(amount):
		return false
	match IslandEnemies.spec(cr.get("isle", &"heimat")):
		&"frost":
			if not frost_cover and player != null and player.has_method("chill"):
				player.chill(IslandEnemies.FROST_X, IslandEnemies.FROST_S)
		&"gift":
			if not frost_cover:
				poison_t = IslandEnemies.POISON_S
		&"glut":
			if not (cr.has("pos") and fire_blocked(_ppos, cr["pos"])):
				ember_t = IslandEnemies.EMBER_S
	return true

## T306: Gift und Glut nachlaufen lassen (auch im Hub-Betrieb: der Schaden am Spieler gehoert dem Client). Glut erlischt in mindestens 0,6 m tiefem Wasser.
func _isle_fx_step(dt: float, ppos: Vector3) -> void:
	if poison_t >= 0.0:
		poison_t -= dt
		if poison_t <= 0.0:
			poison_t = -1.0
			if vitals != null:
				vitals.drain(1)
	if ember_t >= 0.0:
		ember_t -= dt
		if ember_t <= 0.0:
			ember_t = -1.0
			var wet := is_finite(ppos.x) and terrain != null and terrain.water_surface_at(ppos.x, ppos.z) - terrain.height_at(ppos.x, ppos.z) >= IslandEnemies.EMBER_DEEP
			if vitals != null and not wet:
				vitals.drain(1)

func player_deep(ppos: Vector3) -> bool:
	if not is_finite(ppos.x) or terrain == null:
		return false
	return terrain.water_surface_at(ppos.x, ppos.z) - terrain.height_at(ppos.x, ppos.z) >= W_DEEP

func _hide_wolf(cr: Dictionary) -> void:
	if cr["state"] != &"hidden":
		cr["state"] = &"hidden"
		cr["atk"] = &""
		cr["scent"] = -1.0
		var home: Vector3 = cr["home"]
		cr["pos"] = home   # verschwindet bei Tag und taucht nachts an seinem Platz wieder auf

## T153: Schattenwolf (nachts). Verfolgt ab W_SIGHT mit W_SPEED, beisst im Kegel (W_BITE_R, W_BITE_DEG) nach W_WINDUP_S. Geraet der Spieler in tiefes
## Wasser, laeuft eine Frist (W_SCENT_S); danach ist die Spur weg und er kehrt heim (auf dem Heimweg beachtet er den Spieler nicht).
func _wolf_step(i: int, cr: Dictionary, dt: float, ppos: Vector3, dist: float, to_pl: Vector2, deep: bool) -> void:
	if cr["state"] == &"hidden":
		cr["state"] = &"rest"
		cr["t"] = 1.0
	var pos: Vector3 = cr["pos"]
	if cr["state"] == &"chase":   # die Wasser-Frist laeuft in jedem Zustand der Verfolgung, auch waehrend eines Bisses
		if float(cr["scent"]) >= 0.0:
			cr["scent"] = float(cr["scent"]) + dt
			if cr["scent"] >= W_SCENT_S - 1e-6:
				cr["state"] = &"return"   # Spur weg
				cr["scent"] = -1.0
				_prov_clear(cr)
				cr["atk"] = &""
				return
		elif deep:
			cr["scent"] = 0.0   # der Spieler ist ins tiefe Wasser: die Frist beginnt
	if cr["atk"] != &"":
		cr["at"] += dt
		match cr["atk"]:
			&"windup":
				if is_finite(ppos.x):
					cr["yaw"] = atan2(to_pl.y, to_pl.x)
				if cr["at"] >= W_WINDUP_S:
					var near := is_finite(ppos.x) and _in_cone(cr, ppos, W_BITE_R, W_BITE_DEG) and not walled(cr, ppos)   # T223
					var blocked := near and shield_blocks(shield_up, player_yaw, ppos, pos, shield_half)
					var hurt: bool = near and not blocked and not _in_light(Vector2(ppos.x, ppos.z)) and vitals != null and _hurt(cr, dmg_of(cr, W_DAMAGE))
					cr["atk"] = &"strike"
					cr["at"] = 0.0
					attack_struck.emit(i, hurt)
			&"strike":
				if cr["at"] >= STRIKE_S:
					cr["atk"] = &"recover"
					cr["at"] = 0.0
			&"recover":
				if cr["at"] >= RECOVER_S:
					cr["atk"] = &""
					cr["at"] = 0.0
					_end_attack(i, cr)   # T311
		return
	var home: Vector3 = cr["home"]
	if cr["state"] == &"return":
		var to_home := Vector2(home.x - pos.x, home.z - pos.z)
		if to_home.length() < 2.0:
			cr["state"] = &"rest"
			cr["t"] = 2.0
		else:
			_walk(cr, atan2(to_home.y, to_home.x), W_WALK * 2.0 * dt, Vector2(home.x, home.z))
		return
	var chasing: bool = cr["state"] == &"chase"
	var sight: float = W_SIGHT
	var lose: float = W_LOSE
	if is_frost(cr):   # T331: eigene Sicht (tags kuerzer, echte Nacht - nicht die "Nord ist wach"-Rechnung); gerufen: bis HOWL_LOSE
		sight = CreatureTable.row(kind_of(cr))["sicht"]["nacht" if night >= NIGHT_ACTIVE else "tag"]
		if cr.get("called", false):
			sight = HOWL_LOSE
			lose = HOWL_LOSE
	if dist < sight or (chasing and dist < lose):
		cr["state"] = &"chase"
		var ang := atan2(to_pl.y, to_pl.x)
		cr["yaw"] = ang
		if _flank(cr, dt, ppos, W_SPEED, W_BITE_R) or _circle(i, cr, dt, ppos, W_SPEED, W_BITE_R) or _feint(cr, dt, dist):   # T313 / T311
			pass
		elif dist > W_BITE_R * 0.85:
			var arc := _arc(i, cr, dist)   # T311
			for off in [0.0, 0.6, -0.6, 1.2, -1.2]:
				if _walk(cr, ang + arc + off, W_SPEED * dt, Vector2(ppos.x, ppos.z)):
					break
		elif cr["cd"] <= 0.0 and vitals != null and not _in_light(Vector2(ppos.x, ppos.z)):
			cr["atk"] = &"windup"
			cr["at"] = 0.0
			cr["cd"] = W_CD
			attack_started.emit(i)
		_prov_seen(cr, ppos)   # T224
		return
	if _prov_step(cr, dt, W_SPEED):
		return
	chasing = cr["state"] == &"chase"
	if chasing:
		cr["state"] = &"rest"
		cr["t"] = 1.5
		cr["scent"] = -1.0
		_end_encounter(cr)   # T311
		cr.erase("called")   # T331
	cr["t"] -= dt
	var rng: RandomNumberGenerator = cr["rng"]
	if cr["t"] <= 0.0:
		if cr["state"] == &"patrol":
			cr["state"] = &"rest"
			cr["t"] = 1.0 + rng.randf() * 3.0
		else:
			cr["state"] = &"patrol"
			cr["t"] = 2.0 + rng.randf() * 3.0
			var off_home := Vector2(pos.x - home.x, pos.z - home.z)
			cr["yaw"] = atan2(-off_home.y, -off_home.x) if off_home.length() > W_REVIER * 0.5 else rng.randf() * TAU
	if cr["state"] == &"patrol":
		if not _walk(cr, cr["yaw"], W_WALK * dt):
			cr["yaw"] += 1.9

## T153: Bergriese. Wittert auf GI_SCENT (Tag und Nacht), geht mit GI_SPEED (auch durch Wasser), holt bei GI_TRIGGER aus: GI_WARN_S Vorwarnung, dann
## Flaechenschlag auf alle in GI_SLAM_R (GI_DAMAGE, das Schild hilft nicht). Danach Erholung und GI_CD Pause.
func _giant_step(i: int, cr: Dictionary, dt: float, ppos: Vector3, dist: float, to_pl: Vector2) -> void:
	var pos: Vector3 = cr["pos"]
	if cr["state"] == &"stun":
		cr["t"] -= dt
		if cr["t"] <= 0.0:
			cr["state"] = &"chase"
		return
	if cr["atk"] != &"":
		cr["at"] += dt
		match cr["atk"]:
			&"throw":   # T161: Felswurf, Einschlag am Ende der Vorwarnung am Ziel (Ort des Schuetzen beim Treffer)
				var tp := Vector2(float(cr["thx"]), float(cr["thz"]))
				cr["yaw"] = atan2(tp.y - pos.z, tp.x - pos.x)
				if cr["at"] >= TH_WARN_S - 1e-6:
					var near_r: bool = is_finite(ppos.x) and Vector2(ppos.x, ppos.z).distance_to(tp) < TH_R
					var hurt_r: bool = near_r and vitals != null and _hurt(cr, dmg_of(cr, TH_DAMAGE))
					cr["atk"] = &"recover"
					cr["at"] = 0.0
					rock_landed.emit(i, Vector3(tp.x, terrain.height_at(tp.x, tp.y), tp.y), hurt_r)
					attack_struck.emit(i, hurt_r)
			&"windup":
				if cr["at"] >= GI_WARN_S - 1e-6:
					var near: bool = is_finite(ppos.x) and Vector2(ppos.x - pos.x, ppos.z - pos.z).length() <= GI_SLAM_R and not walled(cr, ppos)   # T223
					var hurt: bool = near and vitals != null and _hurt(cr, dmg_of(cr, GI_DAMAGE))
					cr["atk"] = &"strike"
					cr["at"] = 0.0
					cr["cd"] = GI_CD
					attack_struck.emit(i, hurt)
			&"strike":
				if cr["at"] >= STRIKE_S:
					cr["atk"] = &"recover"
					cr["at"] = 0.0
			&"recover":
				if cr["at"] >= GI_RECOVER_S:
					cr["atk"] = &""
					cr["at"] = 0.0
		return
	var home: Vector3 = cr["home"]
	var chasing: bool = cr["state"] == &"chase"
	if dist < GI_SCENT or (chasing and dist < GI_LOSE):
		cr["state"] = &"chase"
		var ang := atan2(to_pl.y, to_pl.x)
		cr["yaw"] = ang
		if dist > GI_TRIGGER:
			var arc := _arc(i, cr, dist)   # T311: Bogen ja, Pause nein (langsam genug)
			for off in [0.0, 0.6, -0.6, 1.2, -1.2]:
				if _walk(cr, ang + arc + off, GI_SPEED * dt, Vector2(ppos.x, ppos.z)):
					break
		elif cr["cd"] <= 0.0:
			cr["atk"] = &"windup"   # Vorwarnung
			cr["at"] = 0.0
			attack_started.emit(i)
		_prov_seen(cr, ppos)   # T224
		return
	if _prov_step(cr, dt, GI_SPEED):
		return
	var to_home := Vector2(home.x - pos.x, home.z - pos.z)
	if to_home.length() > 1.0:
		cr["state"] = &"return"
		_walk(cr, atan2(to_home.y, to_home.x), GI_SPEED * dt, Vector2(home.x, home.z))
	else:
		cr["state"] = &"rest"

## Steht p im Kegel vor der Kreatur (Reichweite r, halber Winkel deg; Blick = yaw in der xz-Ebene)?
static func _in_cone(cr: Dictionary, p: Vector3, r: float, deg: float) -> bool:
	var d := Vector2(p.x - cr["pos"].x, p.z - cr["pos"].z)
	if d.length() > r:
		return false
	if d.length() < 0.001:
		return true
	return d.normalized().dot(Vector2(cos(float(cr["yaw"])), sin(float(cr["yaw"])))) >= cos(deg_to_rad(deg))

## T312: so wenig Leben, dass sie flieht (<= FLEE_FRAC, genau 25 % zaehlt).
static func low_hp(cr: Dictionary) -> bool:
	return CreatureTable.marker(kind_of(cr), "flucht") and float(cr["hp"]) > 0.0 and float(cr["hp"]) <= FLEE_FRAC * max_hp(cr) + 1e-6

func _start_flee(cr: Dictionary, from: Vector3) -> void:
	cr["state"] = &"flee"
	cr["atk"] = &""
	cr["flee"] = FLEE_S
	cr["fx"] = from.x if is_finite(from.x) else float(cr["pos"].x) - cos(float(cr["yaw"]))
	cr["fz"] = from.z if is_finite(from.x) else float(cr["pos"].z) - sin(float(cr["yaw"]))
	cr["regen"] = true
	cr["pause"] = 0.0
	cr.erase("path")
	_prov_clear(cr)

## T312: nach einer Flucht 1 HP je 10 s bis voll, sobald sie nicht mehr flieht oder jagt.
func _regen(cr: Dictionary, dt: float) -> void:
	if not cr.get("regen", false) or cr["state"] in [&"flee", &"chase", &"dead"]:
		return
	cr["regen_t"] = float(cr.get("regen_t", 0.0)) + dt
	while float(cr["regen_t"]) >= REGEN_S - 1e-6:
		cr["regen_t"] = float(cr["regen_t"]) - REGEN_S
		cr["hp"] = minf(float(cr["hp"]) + REGEN_HP, max_hp(cr))
	if float(cr["hp"]) >= max_hp(cr) - 1e-6:
		cr["regen"] = false
		cr["regen_t"] = 0.0

## T312: Flucht und Heimweg danach. Sieht sie mit wenig Leben den Spieler (Sichtweite), flieht sie erneut statt anzugreifen. true = erledigt.
func _flee_step(cr: Dictionary, dt: float, ppos: Vector3, dist: float, is_night: bool) -> bool:
	if not CreatureTable.marker(kind_of(cr), "flucht") or cr["state"] in [&"dead", &"hidden", &"stun"] or (is_night_wolf(cr) and not is_night):
		return false
	var k := kind_of(cr)
	if cr["state"] != &"flee" and low_hp(cr) and is_finite(ppos.x):
		var sight: float = W_SIGHT if is_wolf(cr) else ((R_SIGHT_NIGHT if is_night else R_SIGHT_DAY) if k == &"runner" else (SIGHT_NIGHT if is_night else SIGHT_DAY))
		if dist < sight:
			_start_flee(cr, ppos)
	var pos: Vector3 = cr["pos"]
	if cr["state"] == &"flee":
		if is_finite(ppos.x):   # vor dem Spieler weg (die Bedrohung wandert mit)
			cr["fx"] = ppos.x
			cr["fz"] = ppos.z
		var ang := atan2(pos.z - float(cr["fz"]), pos.x - float(cr["fx"]))
		var spd: float = CreatureTable.row(k)["tempo"]["jagd_nacht" if is_night else "jagd_tag"] if not is_wolf(cr) else W_SPEED   # T425
		for off in [0.0, 0.6, -0.6, 1.2, -1.2, 1.8, -1.8]:
			if _walk(cr, ang + off, spd * dt, Vector2(INF, INF), HOWL_R if is_frost(cr) else 0.0):   # T331: die Flucht endet nicht am Revierrand
				break
		cr["flee"] = float(cr["flee"]) - dt
		if float(cr["flee"]) <= 1e-6:
			cr["state"] = &"return"
			cr["flee"] = 0.0
		return true
	if cr["state"] == &"return" and cr.get("regen", false) and k == &"":   # Nachtkreatur kennt sonst kein "return": heim, dann ruhen
		var home: Vector3 = cr["home"]
		var to_home := Vector2(home.x - pos.x, home.z - pos.z)
		if to_home.length() < 2.0:
			cr["state"] = &"rest"
			cr["t"] = 2.0
		else:
			_walk(cr, atan2(to_home.y, to_home.x), (SPEED_NIGHT if is_night else SPEED_DAY) * dt, Vector2(home.x, home.z))
		return true
	return false

## T312: Jagt sie (ohne Reiz), sah sie den Spieler im vorigen Schritt: Stelle merken. Hat sie ihn im vorigen Schritt verloren (Sicht; nicht Wolf im
## Wasser, nicht Steinlaeufer auf glattem Boden), geht sie zur letzten Sichtung (ins Revier geholt) und sucht dort - ueber den Weg des Reizes (T224).
func _seek_check(cr: Dictionary) -> void:
	if not CreatureTable.marker(kind_of(cr), "sucht"):
		return
	var chasing: bool = cr["state"] == &"chase" and not cr.has("prov")
	var was: bool = cr.get("ch", false)
	cr["ch"] = chasing
	if chasing:
		if is_finite(_ppos_prev.x):
			cr["last_seen"] = Vector2(_ppos_prev.x, _ppos_prev.z)
		return
	if not was or cr["state"] in [&"dead", &"flee", &"stun", &"hidden"] or not cr.has("last_seen") or cr.has("prov"):
		return
	if (is_wolf(cr) or is_runner(cr)) and cr["state"] == &"return":
		return   # T153: Spur im Wasser weg / T150: auf glattem Boden verloren - bleibt wie bisher
	var home: Vector3 = cr["home"]
	var ls: Vector2 = cr["last_seen"]
	var off := ls - Vector2(home.x, home.z)
	var r := revier_r(cr) - SEEK_IN
	if off.length() > r:
		ls = Vector2(home.x, home.z) + off.normalized() * r
	cr.erase("last_seen")
	cr["prov"] = ls
	cr["prov_s"] = -1.0
	cr["prov_block"] = 0.0
	cr["prov_moved"] = 0.0
	cr.erase("path")
	cr["state"] = &"chase"
	cr["ch"] = false

## T311: deterministische Zahl 0..1 aus Index und Zaehler (gleiche Formel in creature_sim.arc_h01).
static func arc_h01(i: int, n: int) -> float:
	var h: int = (i * 73856093) ^ (n * 19349663) ^ 0x5BD1E995
	h = (h * 2654435761) & 0xFFFFFFFF
	return float((h >> 8) & 0xFFFF) / 65535.0

## T311: seitlicher Versatz (rad) beim Verfolgen; die Seite wechselt alle ARC_SWITCH_MIN..MAX s (Zeitpunkte aus arc_h01).
func _arc(i: int, cr: Dictionary, dist: float) -> float:
	if not cr.has("arc_side"):
		cr["arc_side"] = 1.0 if arc_h01(i, 0) < 0.5 else -1.0
		cr["arc_n"] = 0
		cr["arc_next"] = clock + ARC_SWITCH_MIN + (ARC_SWITCH_MAX - ARC_SWITCH_MIN) * arc_h01(i, 1)
	while clock >= float(cr["arc_next"]) - 1e-6:
		cr["arc_side"] = -float(cr["arc_side"])
		cr["arc_n"] = int(cr["arc_n"]) + 1
		cr["arc_next"] = float(cr["arc_next"]) + ARC_SWITCH_MIN + (ARC_SWITCH_MAX - ARC_SWITCH_MIN) * arc_h01(i, int(cr["arc_n"]) + 1)
	var k := clampf((dist - ARC_NEAR) / (ARC_FULL - ARC_NEAR), 0.0, 1.0)
	return float(cr["arc_side"]) * deg_to_rad(ARC_DEG) * k

## T311: Schlag vorbei -> Pause PAUSE_MIN..MAX (aus arc_h01 je Angriff). Wand zwischen ihr und dem Spieler: keine Pause (Umkreisen hinter einer
## Wand hilft nicht, sie bleibt an der Stelle, T223).
## T313: kleinster Winkelabstand (0..PI).
static func ang_diff(a: float, b: float) -> float:
	var d := fposmod(a - b, TAU)
	return minf(d, TAU - d)

## T313: Gruppen je Art bilden und Rollen vergeben. Mitglieder: jagend, ohne Reiz (T224), <= PACK_R vom Spieler. Wie CreatureSim._packs_tick.
func _packs_tick(ppos: Vector3) -> void:
	for cr in list:
		cr.erase("role")
	if not is_finite(ppos.x):
		packs = {}
		return
	var members := {}
	for i in list.size():
		var cr: Dictionary = list[i]
		var k := pack_kind(cr)
		if not CreatureTable.marker(k, "rudel") or cr["state"] != &"chase" or cr.has("prov"):
			continue
		var pos: Vector3 = cr["pos"]
		var d := Vector2(ppos.x - pos.x, ppos.z - pos.z).length()
		if d <= PACK_R:
			if not members.has(k):
				members[k] = []
			members[k].append([d, i])
	var alive := {}
	for k in members:
		var ms: Array = members[k]
		if ms.size() < 2:
			continue
		var crowded := func(m: Array) -> bool: return list[int(m[1])].get("crowd", false)   # T358: Ueberzaehlige hinten
		ms.sort_custom(func(a, b): return crowded.call(b) if crowded.call(a) != crowded.call(b) else (a[0] < b[0] or (a[0] == b[0] and a[1] < b[1])))
		var idx: Array = []
		var held: Array = []
		for m in ms:
			(held if crowded.call(m) else idx).append(int(m[1]))
		for j in held:
			var hw: Dictionary = list[j]
			hw["role"] = &"wait"
			hw["slot"] = atan2(hw["pos"].z - ppos.z, hw["pos"].x - ppos.x)
		if idx.is_empty():
			continue
		var g: Dictionary = packs.get(k, {"atk": -1, "next": -1.0, "n": 0})
		var top := idx.slice(0, PACK_ACTIVE)
		var why := "neu" if int(g["atk"]) < 0 else ("weg" if not (int(g["atk"]) in top) else ("treffer" if g.get("hit", false) else "zeit"))
		if why != "zeit" or clock >= float(g["next"]) - 1e-9:
			var nw: int = idx[0]
			if why == "zeit" or why == "treffer":
				for j in idx:
					if j != int(g["atk"]):
						nw = j
						break
			g["atk"] = nw
			g["hit"] = false
			g["n"] = int(g["n"]) + 1
			g["next"] = clock + PACK_SWITCH_MIN + (PACK_SWITCH_MAX - PACK_SWITCH_MIN) * arc_h01(nw + 1000, int(g["n"]))
			role_log.append([snappedf(clock, 0.01), String(k), nw, why])
			if role_log.size() > 200:
				role_log = role_log.slice(role_log.size() - 200)
		alive[k] = g
		var a: Dictionary = list[int(g["atk"])]
		a["role"] = &"atk"
		var ap: Vector3 = a["pos"]
		var th_now := atan2(ap.z - ppos.z, ap.x - ppos.x)
		if not g.has("th") or int(g.get("th_atk", -1)) != int(g["atk"]):   # neuer Angreifer: Anker auf ihn
			g["th"] = th_now
			g["th_atk"] = int(g["atk"])
		else:   # Anker folgt dem Angreifer langsam (sein Bogen soll die Plaetze nicht hin und her werfen)
			var dth := fposmod(th_now - float(g["th"]) + PI, TAU) - PI
			var lim := deg_to_rad(PACK_ANCHOR_RATE) * _pack_dt
			g["th"] = float(g["th"]) + clampf(dth, -lim, lim)
		var th_a: float = g["th"]
		var act: Array = []
		for j in top:
			if j != int(g["atk"]):
				act.append(list[j])
		var kk := act.size()
		var slots: Array = []
		for j in kk:
			slots.append(th_a + TAU * float(j + 1) / float(kk + 1))
		if kk == 2:   # Zuordnung mit dem kuerzeren Weg (jeder bleibt auf seiner Seite)
			var p0: Vector3 = act[0]["pos"]
			var p1: Vector3 = act[1]["pos"]
			var c0 := atan2(p0.z - ppos.z, p0.x - ppos.x)
			var c1 := atan2(p1.z - ppos.z, p1.x - ppos.x)
			if ang_diff(c0, slots[0]) + ang_diff(c1, slots[1]) > ang_diff(c0, slots[1]) + ang_diff(c1, slots[0]):
				slots.reverse()
		for j in kk:
			act[j]["role"] = &"flank"
			act[j]["slot"] = slots[j]
		for j in range(PACK_ACTIVE, idx.size()):
			var w: Dictionary = list[idx[j]]
			var wp: Vector3 = w["pos"]
			w["role"] = &"wait"
			w["slot"] = atan2(wp.z - ppos.z, wp.x - ppos.x)
	packs = alive

## T313: Flankierer/Wartende: zum Platz auf dem Ring um den Spieler, Blick zum Spieler, kein Angriff. true, wenn die Rolle das uebernimmt.
func _flank(cr: Dictionary, dt: float, ppos: Vector3, spd: float, reach: float) -> bool:
	var role: StringName = cr.get("role", &"")
	if not (role == &"flank" or role == &"wait") or not is_finite(ppos.x) or walled(cr, ppos):   # hinter einer Wand: erst herum wie ohne Gruppe
		return false
	var ring := reach + (FLANK_RING if role == &"flank" else WAIT_RING)
	var home: Vector3 = cr["home"]
	var rr := revier_r(cr) + ring
	var br := body_r(cr)
	var pp := Vector2(ppos.x, ppos.z)
	var slot: float = cr["slot"]
	if not _slot_free(pp, ppos.y, slot, ring, Vector2(home.x, home.z), rr, br):   # naechster freie Platz; keiner frei: wie ohne Gruppe
		var found := false
		for d in range(10, 181, 10):
			for sg in [1.0, -1.0]:
				var cand: float = slot + deg_to_rad(float(d)) * float(sg)
				if not found and _slot_free(pp, ppos.y, cand, ring, Vector2(home.x, home.z), rr, br):
					slot = cand
					found = true
		if not found:
			return false
	var pos: Vector3 = cr["pos"]
	var cur := atan2(pos.z - ppos.z, pos.x - ppos.x)
	var rc := maxf(Vector2(pos.x, pos.z).distance_to(pp), 0.1)
	var dth := fposmod(slot - cur + PI, TAU) - PI
	var k := pack_kind(cr)
	if role == &"flank" and packs.has(k):   # nicht am Angreifer vorbei: liegt er auf dem kurzen Weg, den langen nehmen
		var ap: Vector3 = list[int(packs[k]["atk"])]["pos"]
		var da := fposmod(atan2(ap.z - ppos.z, ap.x - ppos.x) - cur + PI, TAU) - PI
		if da * dth > 0.0 and absf(da) < absf(dth):
			dth -= signf(dth) * TAU
	spd *= FLANK_X
	var step := maxf(spd * dt * 1.5 / ring, minf(absf(dth), 1.2) if rc > ring + 2.0 else 0.0)   # aus der Ferne schon zum Platz hin, nah um den Kreis
	var th := cur + clampf(dth, -step, step)
	var goal := Vector2(ppos.x + cos(th) * ring, ppos.z + sin(th) * ring)
	var dg := goal.distance_to(Vector2(pos.x, pos.z))
	if dg > 0.05:
		var ang := atan2(goal.y - pos.z, goal.x - pos.x)
		for off in [0.0, 0.7, -0.7, 1.4, -1.4]:
			if _walk(cr, ang + off, minf(spd * dt, dg), goal, ring):
				break
	cr["yaw"] = atan2(ppos.z - float(cr["pos"].z), ppos.x - float(cr["pos"].x))
	return true

func _slot_free(pp: Vector2, py: float, th: float, ring: float, home: Vector2, rr: float, br: float) -> bool:
	var g := pp + Vector2(cos(th), sin(th)) * ring
	if g.distance_to(home) > rr:
		return false
	return builder == null or not builder.creature_line_blocked(pp, g, py, br, false)

## T313: der Angreifer wurde getroffen - beim naechsten Schritt rueckt der Naechste nach.
func _pack_hit(i: int) -> void:
	for g in packs.values():
		if int(g["atk"]) == i:
			g["hit"] = true

func _end_attack(i: int, cr: Dictionary) -> void:
	cr["n_atk"] = int(cr.get("n_atk", 0)) + 1
	cr["pause"] = PAUSE_MIN + (PAUSE_MAX - PAUSE_MIN) * arc_h01(i, 100 + int(cr["n_atk"]))
	if not is_finite(_ppos.x) or walled(cr, _ppos):
		cr["pause"] = 0.0

## T311: in der Pause den Spieler umkreisen (Radius reach + PAUSE_RING), Seite wie der Bogen; versperrt -> Seite wechseln. true, solange Pause.
func _circle(i: int, cr: Dictionary, dt: float, ppos: Vector3, spd: float, reach: float) -> bool:
	if float(cr.get("pause", 0.0)) <= 0.0 or not is_finite(ppos.x):
		return false
	cr["pause"] = maxf(float(cr["pause"]) - dt, 0.0)
	if not cr.has("arc_side"):
		_arc(i, cr, 0.0)
	var pos: Vector3 = cr["pos"]
	var ring := reach + PAUSE_RING
	var th := atan2(pos.z - ppos.z, pos.x - ppos.x)
	var th2 := th + (0.0 if cr.get("role", &"") == &"atk" else float(cr["arc_side"]) * spd * dt / maxf(ring, 0.5))   # T313: in der Gruppe tritt der Angreifer nur zurueck
	var goal := Vector2(ppos.x + cos(th2) * ring, ppos.z + sin(th2) * ring)
	var d := goal.distance_to(Vector2(pos.x, pos.z))
	if d > 1e-3:
		if not _walk(cr, atan2(goal.y - pos.z, goal.x - pos.x), minf(spd * dt, d), goal):
			cr["arc_side"] = -float(cr["arc_side"])   # an Wand oder Revierrand: andersherum
	cr["yaw"] = atan2(ppos.z - float(cr["pos"].z), ppos.x - float(cr["pos"].x))
	return true

## T311: Wolf/Steinlaeufer - einmal je Begegnung bei FEINT_R m FEINT_S s stehen. true, solange er steht.
func _feint(cr: Dictionary, dt: float, dist: float) -> bool:
	if float(cr.get("feint", 0.0)) > 0.0:
		cr["feint"] = maxf(float(cr["feint"]) - dt, 0.0)
		return true
	if not cr.get("feinted", false) and dist <= FEINT_R:
		cr["feinted"] = true
		cr["feint"] = FEINT_S - dt
		return true
	return false

## T311: Begegnung vorbei (Verfolgung endet): Antaeuschen wieder frei, Pause aus.
static func _end_encounter(cr: Dictionary) -> void:
	cr["feinted"] = false
	cr["pause"] = 0.0

## T151: geteilter Aggro-Zustand je Ruine. Spieler im Umkreis G_AGGRO_R -> Aggro; G_LEAVE_S lang draussen -> Aggro aus (beide gehen heim, reglos).
func _groups_tick(dt: float, ppos: Vector3) -> void:
	for g in guard_groups.values():
		if not g["awake"]:
			continue
		var inside: bool = is_finite(ppos.x) and Vector2(ppos.x - float(g["gx"]), ppos.z - float(g["gz"])).length() <= G_AGGRO_R
		if inside:
			g["aggro"] = true
			g["away"] = 0.0
		elif g["aggro"]:
			g["away"] += dt
			if g["away"] >= G_LEAVE_S:
				g["aggro"] = false
				g["away"] = 0.0

## T151: Ein Schritt des Ruinenwaechters (lokale KI; der Hub spiegelt das in creature_sim.py). dormant: nichts (auch nicht beim Vorbeilaufen).
## idle: wach, reglos am Posten. chase: zum Spieler (nur im Umkreis), Ausholen G_WINDUP_S, Schlag im Kegel. return: zurueck zum Posten.
func _guard_step(i: int, cr: Dictionary, dt: float, ppos: Vector3) -> void:
	var g: Dictionary = guard_groups[cr["site"]]
	if cr["state"] == &"dormant":
		return
	if cr["state"] == &"stun":
		cr["t"] -= dt
		if cr["t"] <= 0.0:
			cr["state"] = &"chase" if g["aggro"] else &"return"
		return
	var pos: Vector3 = cr["pos"]
	if cr["state"] == &"retreat":   # T201: 2 s mit 1,5-fachem Tempo zum Posten, dann wieder normal
		var back := Vector2(float(cr["home"].x) - pos.x, float(cr["home"].z) - pos.z)
		if back.length() > 0.05:
			_walk(cr, atan2(back.y, back.x), minf(G_SPEED * G_RETREAT_X * dt, back.length()), Vector2(float(cr["home"].x), float(cr["home"].z)))
		cr["t"] -= dt
		if cr["t"] <= 1e-6:
			cr["state"] = &"chase" if g["aggro"] else &"return"
		return
	var inside: bool = is_finite(ppos.x) and Vector2(ppos.x - float(g["gx"]), ppos.z - float(g["gz"])).length() <= G_AGGRO_R
	if cr["atk"] != &"":
		cr["at"] += dt
		match cr["atk"]:
			&"windup":
				if inside:
					cr["yaw"] = atan2(ppos.z - pos.z, ppos.x - pos.x)
				if cr["at"] >= G_WINDUP_S - 1e-6:   # Rundung beim Aufsummieren von dt
					var near: bool = is_finite(ppos.x) and guard_cone(cr, ppos.x, ppos.z) and not walled(cr, ppos)   # T223
					var blocked := near and shield_blocks(shield_up, player_yaw, ppos, pos, shield_half)
					var hurt: bool = near and not blocked and vitals != null and _hurt(cr, dmg_of(cr, G_DAMAGE))
					cr["atk"] = &"strike"
					cr["at"] = 0.0
					attack_struck.emit(i, hurt)
			&"strike":
				if cr["at"] >= STRIKE_S:
					cr["atk"] = &"recover"
					cr["at"] = 0.0
			&"recover":
				if cr["at"] >= RECOVER_S:
					cr["atk"] = &""
					cr["at"] = 0.0
					_end_attack(i, cr)   # T311
					cr["pause"] = minf(float(cr["pause"]), maxf(float(cr.get("due", 0.0)) - clock - dt, 0.0))   # T311: der Takt G_PERIOD (T151) bleibt
		return
	var home: Vector3 = cr["home"]
	if cr.has("prov") and not inside:   # T224: gereizt, Schuetze ausserhalb des Reviers
		_prov_step(cr, dt, G_SPEED)
		return
	cr.erase("prov")
	if not g["aggro"] or (not inside and cr["state"] == &"return"):   # T224: nach dem Aufgeben heim, auch wenn ein anderer noch sucht
		var to_home := Vector2(home.x - pos.x, home.z - pos.z)
		if to_home.length() > 0.5:
			cr["state"] = &"return"
			var spd := G_SPEED * (G_RETREAT_X if cr.get("leash_home", false) else 1.0)   # T254: Heimweg von der Leine mit Rueckzugstempo
			_walk(cr, atan2(to_home.y, to_home.x), minf(spd * dt, to_home.length()), Vector2(home.x, home.z))
		else:
			cr["state"] = &"idle"
			cr.erase("leash_home")
		return
	cr["state"] = &"chase"
	if not inside:
		cr["leash_home"] = true   # T254: kein Spieler im Revier -> heim, nicht stehen bleiben (G_LEAVE_S laeuft in der Gruppe weiter)
		if Vector2(pos.x - float(g["gx"]), pos.z - float(g["gz"])).length() >= G_AGGRO_R - G_EDGE:
			cr["state"] = &"retreat"   # T201: an der Grenze sofort umdrehen (2 s, Treffer prallen ab)
			cr["t"] = G_RETREAT_S
		else:
			cr["state"] = &"return"
		_guard_step(i, cr, dt, ppos)
		return
	cr.erase("leash_home")
	var to_pl := Vector2(ppos.x - pos.x, ppos.z - pos.z)
	var ang := atan2(to_pl.y, to_pl.x)
	cr["yaw"] = ang
	if _circle(i, cr, dt, ppos, G_SPEED, G_HIT_R * 0.8 - PAUSE_RING - 0.2):   # T311: im Schlagkreis bleiben (Takt G_PERIOD)
		pass
	elif to_pl.length() > G_HIT_R * 0.8:
		var arc := _arc(i, cr, to_pl.length())   # T311
		for off in [0.0, 0.7, -0.7, 1.4, -1.4]:
			if _walk(cr, ang + arc + off, G_SPEED * dt, Vector2(ppos.x, ppos.z)):
				break
	elif clock >= float(cr.get("due", 0.0)) - 1e-6 and clock >= float(g["next_atk"]) - 1e-6 and vitals != null:
		# Plan nach vorgesehenen Zeitpunkten (wie im Hub): das Bildraster verschiebt einen Schlag hoechstens um ein Bild, ohne sich aufzusummieren
		var planned := maxf(float(cr.get("due", 0.0)), float(g["next_atk"]))
		if planned < clock - dt - 1e-6:
			planned = clock   # lange nicht in Reichweite: ab jetzt
		cr["atk"] = &"windup"
		cr["at"] = 0.0
		cr["due"] = planned + G_PERIOD
		g["next_atk"] = planned + G_GAP
		attack_started.emit(i)

## T150: Ein Schritt des Steinlaeufers (lokale KI; der Hub spiegelt das in creature_sim.py). Ablauf: Verfolgen -> Ducken (R_WINDUP_S, zielt) -> Sprung
## (R_JUMP_S, feste Strecke min(Abstand, R_JUMP_DIST), Treffer bei der Landung) -> Erholung (R_RECOVER_S, verwundbar) -> Pause. Auf ebenem Boden
## (< R_FLAT_DEG) verliert er den Spieler nach R_LOSE_S und kehrt ins Revier zurueck (&"return").
func _runner_step(i: int, cr: Dictionary, dt: float, ppos: Vector3, is_night: bool, dist: float, to_pl: Vector2) -> void:
	var pos: Vector3 = cr["pos"]
	match cr["atk"]:
		&"windup":
			cr["at"] += dt
			if is_finite(ppos.x):
				cr["yaw"] = atan2(to_pl.y, to_pl.x)
			if cr["at"] >= R_WINDUP_S:
				var reach := minf(dist, R_JUMP_DIST) if is_finite(ppos.x) else R_JUMP_DIST
				var ang: float = cr["yaw"]
				cr["jx"] = pos.x
				cr["jz"] = pos.z
				var land := Vector2(pos.x + cos(ang) * reach, pos.z + sin(ang) * reach)
				if builder != null:
					land = _sweep(Vector2(pos.x, pos.z), land, pos.y, body_r(cr))   # T223: springt nicht durch die Wand
				cr["lx"] = land.x
				cr["lz"] = land.y
				cr["atk"] = &"jump"
				cr["at"] = 0.0
			return
		&"jump":
			cr["at"] += dt
			var t := clampf(float(cr["at"]) / R_JUMP_S, 0.0, 1.0)
			var x := lerpf(float(cr["jx"]), float(cr["lx"]), t)
			var z := lerpf(float(cr["jz"]), float(cr["lz"]), t)
			cr["pos"] = Vector3(x, terrain.height_at(x, z), z)
			if cr["at"] >= R_JUMP_S:
				var land := Vector3(float(cr["lx"]), 0.0, float(cr["lz"]))
				var near: bool = is_finite(ppos.x) and Vector2(ppos.x - land.x, ppos.z - land.z).length() <= R_HIT_R and not _in_light(Vector2(ppos.x, ppos.z)) and not walled(cr, ppos)   # T223
				var blocked: bool = near and shield_blocks(shield_up, player_yaw, ppos, land, shield_half)
				var hurt: bool = near and not blocked and vitals != null and _hurt(cr, dmg_of(cr, R_DAMAGE))
				cr["atk"] = &"recover"
				cr["at"] = 0.0
				cr["cd"] = R_CD
				attack_struck.emit(i, hurt)
			return
		&"recover":
			cr["at"] += dt
			if cr["at"] >= R_RECOVER_S:
				cr["atk"] = &""
				cr["at"] = 0.0
				_end_attack(i, cr)   # T311
			return
	var home: Vector3 = cr["home"]
	var here := Vector2(pos.x, pos.z)
	var to_home := Vector2(home.x - pos.x, home.z - pos.z)
	if cr["state"] == &"return":
		if to_home.length() < 3.0:
			cr["state"] = &"rest"
			cr["t"] = 2.0
			cr["flat_t"] = 0.0
		else:
			_walk(cr, atan2(to_home.y, to_home.x), (R_SPEED_NIGHT if is_night else R_SPEED_DAY) * dt, Vector2(home.x, home.z))
		return
	var sight := R_SIGHT_NIGHT if is_night else R_SIGHT_DAY
	var chasing: bool = cr["state"] == &"chase"
	if dist < sight or (chasing and dist < LOSE):
		cr["state"] = &"chase"
		var ang := atan2(to_pl.y, to_pl.x)
		cr["yaw"] = ang
		if slope_deg(terrain, pos.x, pos.z) < R_FLAT_DEG:
			cr["flat_t"] += dt
			if cr["flat_t"] >= R_LOSE_S:
				cr["state"] = &"return"   # verliert den Spieler auf glattem Boden
				cr["flat_t"] = 0.0
				_prov_clear(cr)
				return
		else:
			cr["flat_t"] = 0.0
		var rspd := R_SPEED_NIGHT if is_night else R_SPEED_DAY
		if _flank(cr, dt, ppos, rspd, R_JUMP_FROM) or _circle(i, cr, dt, ppos, rspd, R_JUMP_FROM) or _feint(cr, dt, dist):   # T313 / T311
			_prov_seen(cr, ppos)   # T224
			return
		if dist <= R_JUMP_FROM:
			_prov_seen(cr, ppos)   # T224
			if cr["cd"] <= 0.0 and vitals != null and not _in_light(Vector2(ppos.x, ppos.z)):
				cr["atk"] = &"windup"
				cr["at"] = 0.0
				attack_started.emit(i)
			return
		var spd := R_SPEED_NIGHT if is_night else R_SPEED_DAY
		var arc := _arc(i, cr, dist)   # T311
		for off in [0.0, 0.7, -0.7, 1.4, -1.4]:
			if _walk(cr, ang + arc + off, spd * dt, Vector2(ppos.x, ppos.z)):
				break
		_prov_seen(cr, ppos)   # T224
		return
	if _prov_step(cr, dt, R_SPEED_NIGHT if is_night else R_SPEED_DAY):
		return
	chasing = cr["state"] == &"chase"
	if chasing:
		cr["state"] = &"rest"
		cr["t"] = 1.5
		_end_encounter(cr)   # T311
	cr["flat_t"] = 0.0
	cr["t"] -= dt
	var rng: RandomNumberGenerator = cr["rng"]
	if cr["t"] <= 0.0:
		if cr["state"] == &"patrol":
			cr["state"] = &"rest"
			cr["t"] = (1.0 + rng.randf() * 2.0) if is_night else (6.0 + rng.randf() * 6.0)
		else:
			cr["state"] = &"patrol"
			cr["t"] = 2.0 + rng.randf() * 3.0
			cr["yaw"] = atan2(to_home.y, to_home.x) if to_home.length() > R_REVIER * 0.8 else rng.randf() * TAU
	if cr["state"] == &"patrol":
		if not _walk(cr, cr["yaw"], (SPEED_NIGHT if is_night else SPEED_DAY) * dt):
			cr["yaw"] += 1.9

## T133: Anzeige im Hub-Betrieb: zu den vom Hub gemeldeten Stellen gleiten (kein Sprung groesser als HUB_SPEED * dt), Angriffsphasen laufen mit.
func _advance_hub(dt: float, ppos: Vector3) -> void:
	for i in list.size():
		var cr := list[i]
		cr["flash"] = maxf(float(cr["flash"]) - dt, 0.0)
		if not _l2h.is_empty() and hub_of(i) < 0 and cr["state"] != &"dead":   # T242: lokales Tier ohne Hub-Gegenstueck
			cr["orphan"] = float(cr.get("orphan", 0.0)) + dt
			if float(cr["orphan"]) >= ORPHAN_S and not cr.get("orphan_hid", false):
				cr["orphan_hid"] = true
				cr["state"] = &"hidden"
				orphans_hidden += 1
				print("Lokales Tier %d (%s, Heimat %.0f, %.0f) ohne Hub-Gegenstueck - nach %.0f s ausgeblendet" % [i, hub_kind(cr), (cr["home"] as Vector3).x, (cr["home"] as Vector3).z, ORPHAN_S])
		_howl_check(i, cr)   # T331
		if cr["state"] == &"dead":
			continue
		if is_runner(cr) and cr["atk"] == &"jump":   # T150: Sprung aus Start und Landepunkt (vom Hub), nicht gleiten
			cr["at"] += dt
			var jt := clampf(float(cr["at"]) / R_JUMP_S, 0.0, 1.0)
			var jx := lerpf(float(cr["jx"]), float(cr["lx"]), jt)
			var jz := lerpf(float(cr["jz"]), float(cr["lz"]), jt)
			cr["pos"] = Vector3(jx, terrain.height_at(jx, jz), jz)
			continue
		if cr.has("tx"):
			var pos: Vector3 = cr["pos"]
			var to := Vector2(float(cr["tx"]) - pos.x, float(cr["tz"]) - pos.z)
			var step := minf(to.length(), HUB_SPEED * dt)
			if to.length() > 0.001:
				var q := Vector2(pos.x, pos.z) + to.normalized() * step
				cr["pos"] = Vector3(q.x, terrain.height_at(q.x, q.y), q.y)
		if is_ember(cr) and cr["state"] != &"dead":
			_hover(cr)   # T334
		if Dragon.is_dragon(cr) and cr["state"] != &"dead":   # T335
			cr["alt"] = move_toward(float(cr["alt"]), float(cr.get("ta", cr["alt"])), Dragon.CLIMB * 1.2 * dt)
			_dragon_height(cr)
			if cr["atk"] == &"strike" and float(cr["at"]) == 0.0:
				_dragon_blaze(cr)
		if is_eagle(cr) and cr["state"] != &"dead":   # T333: Hoehe nachfuehren (Hub sendet "alt" ueber Grund)
			cr["alt"] = move_toward(float(cr["alt"]), float(cr.get("ta", cr["alt"])), EA_DIVE * 1.2 * dt)
			var at_e: Vector3 = cr["pos"]
			cr["pos"] = Vector3(at_e.x, eagle_y(cr, at_e.x, at_e.z, float(cr["alt"])), at_e.z)
		if cr["atk"] != &"":
			cr["at"] += dt
	for i in _strike_pending.keys():
		_strike_pending[i] += dt
		if _strike_pending[i] > 0.25:   # der Hub hat keinen Treffer auf mich gemeldet: daneben (oder ein anderer Spieler war das Ziel)
			_strike_pending.erase(i)
			attack_struck.emit(i, false)
	_sync()
	_update_bars(ppos)

func i_of(cr: Dictionary) -> int:
	return list.find(cr)

## T100: Angriffsphasen fortschreiben. Ausholen: der Gegner bleibt stehen und dreht sich zum Spieler; am Ende faellt der Schlag (Treffer nur, wenn der
## Spieler dann noch in Reichweite und nicht im Licht ist). Danach Zuschlagen (Nachschwung) und Erholen, dann Angriffspause.
func _attack_step(i: int, cr: Dictionary, dt: float, ppos: Vector3) -> void:
	cr["at"] += dt
	var ag: Dictionary = CreatureTable.row(kind_of(cr))["angriff"]   # T425
	match cr["atk"]:
		&"windup":
			if is_finite(ppos.x):
				cr["yaw"] = atan2(ppos.z - cr["pos"].z, ppos.x - cr["pos"].x)
			if cr["at"] >= WINDUP_S:
				var near: bool = is_finite(ppos.x) and Vector2(ppos.x - cr["pos"].x, ppos.z - cr["pos"].z).length() <= float(ag["reichweite"]) * STRIKE_REACH and not _in_light(Vector2(ppos.x, ppos.z)) and not walled(cr, ppos)   # T223
				if near and is_crab(cr):
					near = face_angle(cr, ppos, float(cr.get("face", cr["yaw"]))) <= CRAB_GRIP_DEG   # T330: die Zange greift nicht nach hinten
				var blocked := near and shield_blocks(shield_up, player_yaw, ppos, cr["pos"], shield_half)   # T149
				var hurt: bool = near and not blocked and vitals != null and _hurt(cr, dmg_of(cr, int(ag["schaden"])))
				cr["atk"] = &"strike"
				cr["at"] = 0.0
				cr["cd"] = float(ag["pause"])
				attack_struck.emit(i, hurt)
		&"strike":
			if cr["at"] >= STRIKE_S:
				cr["atk"] = &"recover"
				cr["at"] = 0.0
		&"recover":
			if cr["at"] >= RECOVER_S:
				cr["atk"] = &""
				cr["at"] = 0.0
				_end_attack(i, cr)   # T311

## T163: Ausholen 0..1: voller Ausschlag nach WIND_PEAK der Ausholzeit `dur`, dann Innehalten am Umkehrpunkt.
static func windup_k(at: float, dur: float) -> float:
	return smoothstep(0.0, 1.0, clampf(at / (dur * WIND_PEAK), 0.0, 1.0))

## Neigung (rad um die Querachse; + = Kopf nach hinten, - = nach vorn) und Streckung der Kreatur i im Angriff.
func attack_pose(i: int) -> Vector2:
	var cr := list[i]
	var at: float = cr["at"]
	match cr["atk"]:
		&"windup":
			var kw := windup_k(at, G_WINDUP_S if is_guard(cr) else WINDUP_S)
			return Vector2(LEAN_BACK * kw, WIND_RISE * kw)
		&"strike":
			var k := clampf(at / STRIKE_S, 0.0, 1.0)
			return Vector2(lerpf(LEAN_BACK, -LEAN_FWD, k), lerpf(WIND_RISE, STRETCH, k))
		&"recover":
			var k2 := smoothstep(0.0, 1.0, clampf(at / RECOVER_S, 0.0, 1.0))
			return Vector2(lerpf(-LEAN_FWD, 0.0, k2), STRETCH * (1.0 - k2))
	return Vector2.ZERO

func _revive(cr: Dictionary) -> void:
	var home: Vector3 = cr["home"]
	var off := 5.0 if kind_of(cr) == &"" else 0.0
	cr["pos"] = Vector3(home.x + off, terrain.height_at(home.x + off, home.z), home.z)
	cr["hp"] = max_hp(cr)
	cr["flash"] = 0.0
	cr["state"] = &"rest"
	if is_guard(cr):
		cr["state"] = &"idle" if guard_groups[cr["site"]]["awake"] else &"dormant"
	cr["atk"] = &""
	cr["t"] = 2.0
	cr["cd"] = 1.0
	_prov_clear(cr)
	for key in ["flee", "regen", "regen_t", "last_seen", "ch"]:   # T312
		cr.erase(key)

## Alle Kreaturen beruhigen (nach Ohnmacht).
func calm() -> void:
	for g in guard_groups.values():
		g["aggro"] = false
		g["away"] = 0.0
	for cr in list:
		_prov_clear(cr)   # T224
		cr.erase("ch")   # T312: beruhigt - keine Suche nach der letzten Sichtung
		cr.erase("last_seen")
		if is_guard(cr):
			if cr["state"] != &"dead" and cr["state"] != &"dormant":
				cr["state"] = &"return"
				cr["atk"] = &""
			continue
		if cr["state"] != &"dead":
			cr["state"] = &"rest"
			cr["atk"] = &""
			cr["t"] = 3.0
			cr["cd"] = 2.0

# ---------------------------------------------------------------- Kampf

## Treffer auf Kreatur i. Gibt true, wenn sie dadurch erledigt wurde. damage <= 0 (leere Hand) bewirkt nichts.
func hit(i: int, damage: float, from: Vector3 = Vector3(INF, 0, INF), knock: bool = true, melee_dodge: bool = true) -> bool:   # T152: Kommazahlen (Pfeil halb gespannt 1,5)
	var cr := list[i]
	if damage <= 0 or cr["state"] == &"dead" or cr["state"] == &"hidden":
		return false
	if cr["state"] == &"retreat":   # T201: zieht sich zurueck - kein Ziel
		deflected.emit(i)
		return false
	if Dragon.is_dragon(cr):   # T335: keine Betaeubung, kein Rueckstoss; im Flug trifft nur der Bogen; tot bleibt tot
		if cr["state"] == &"fly" and knock:
			deflected.emit(i)
			return false
		cr["hp"] -= damage
		cr["flash"] = FLASH_S
		if cr["state"] != &"chase" and cr["state"] != &"fly":
			cr["state"] = &"chase"
			cr["atk"] = &""
			cr["ph_t"] = 0.0
		var dead: bool = cr["hp"] <= 0
		if dead:
			cr["state"] = &"dead"
			cr["atk"] = &""
			cr["alt"] = 0.0
			cr["pos"] = Vector3(cr["pos"].x, terrain.height_at(cr["pos"].x, cr["pos"].z), cr["pos"].z)
			burst(i, cr["pos"])
		_sync()
		_update_bars(_ppos)
		hit_landed.emit(i, dead, cr["pos"])
		return dead
	if CreatureTable.marker(kind_of(cr), "panzer_vorn"):   # T330: Panzer vorn (vor allem anderen: kein Schaden, keine Betaeubung)
		damage = armored_damage(cr, damage, from)
		if damage <= 0:
			if cr["state"] in [&"rest", &"patrol"]:
				cr["state"] = &"chase"
			deflected.emit(i)
			return false
	cr.erase("crowd")   # T358: wer angegriffen wird, ist dran (er wehrt sich, ein anderer weicht)
	cr["front"] = true
	if melee_dodge and is_runner(cr) and cr["atk"] != &"recover" and cr["state"] != &"stun" and (cr["rng"] as RandomNumberGenerator).randf() < R_DODGE:
		dodged.emit(i)   # T150: ausgewichen (nur in Erholung oder benommen trifft jeder Hieb)
		return false
	if is_guard(cr):   # T151: ein Hieb weckt die ganze Gruppe (auch vor dem Nehmen)
		var g: Dictionary = guard_groups[cr["site"]]
		wake_site(cr["site"])
		g["aggro"] = true
		g["away"] = 0.0
	cr["hp"] -= damage
	_pack_hit(i)   # T313
	cr["flash"] = FLASH_S
	if cr["hp"] <= 0:
		cr["state"] = &"dead"
		cr["atk"] = &""
		cr["respawn"] = RESPAWN_S
		_sync()
		burst(i, cr["pos"])   # T165: im selben Bild wie der Treffer
		if is_eagle(cr):   # T333: er faellt herab, die Feder liegt am Boden
			cr["alt"] = 0.0
			cr["pos"] = Vector3(cr["pos"].x, terrain.height_at(cr["pos"].x, cr["pos"].z), cr["pos"].z)
		if kind_of(cr) == &"alpha":
			_pack_flee(cr, from)   # T331
		hit_landed.emit(i, true, cr["pos"])
		return true
	if is_eagle(cr):   # T333: keine Betaeubung, kein Rueckstoss (er fliegt weiter; am Boden bleibt die Zeit, wie sie ist)
		_sync()
		_update_bars(_ppos)
		hit_landed.emit(i, false, cr["pos"])
		return false
	if is_giant(cr) and cr["atk"] == &"throw":   # T161: ein Treffer unterbricht den Felswurf nicht
		_sync()
		_update_bars(_ppos)
		hit_landed.emit(i, false, cr["pos"])
		return false
	if cr["state"] == &"flee" or low_hp(cr):   # T312: flieht (weiter) - kein Betaeuben, kein Reiz, kein Gegenangriff
		if cr["state"] != &"flee":
			_start_flee(cr, from)
		_sync()
		_update_bars(_ppos)
		hit_landed.emit(i, false, cr["pos"])
		return false
	# zurueckgestossen und kurz benommen
	var before: Vector3 = cr["pos"]
	var away := Vector2(cr["pos"].x - from.x, cr["pos"].z - from.z) if is_finite(from.x) else Vector2.ZERO
	var ang: float = atan2(away.y, away.x) if away.length() > 0.01 else float(cr["yaw"]) + PI
	if knock and not is_guard(cr) and not is_giant(cr):   # T153: der Riese wankt nicht; T151: Stein, kein Rueckstoss; T152: Pfeile stossen nicht zurueck
		var face: float = cr["yaw"]
		_walk(cr, ang, KNOCKBACK / IslandEnemies.speed_factor(cr.get("isle", &"heimat")))   # T306: Rueckstoss unabhaengig vom Inseltempo
		if is_crab(cr):
			cr["yaw"] = face   # T330: der Stoss dreht sie nicht
		if is_ember(cr):
			_hover(cr)   # T334
	cr["state"] = &"stun"
	cr["atk"] = &""   # T100: ein Treffer unterbricht den Angriff
	cr["t"] = STUN_S
	cr["kb"] = Vector2(cr["pos"].x - before.x, cr["pos"].z - before.z).length()   # tatsaechlicher Rueckstoss (m)
	_sync()
	_update_bars(_ppos)
	hit_landed.emit(i, false, cr["pos"])
	return false

## T161: Sieht Kreatur cr den Schuetzen an `from`? Nicht im Schlaf (dormant), verborgen, benommen, tot; der Steinlaeufer nicht in der Erholung.
## Sonst: Schuetze in Sichtweite (DODGE_SEE) oder die Kreatur verfolgt schon.
func sees_shooter(cr: Dictionary, from: Vector3) -> bool:
	var st: StringName = cr["state"]
	if st == &"dead" or st == &"hidden" or st == &"dormant" or st == &"stun" or not is_finite(from.x):
		return false
	if is_runner(cr) and cr["atk"] == &"recover":
		return false
	var d := Vector2(from.x - cr["pos"].x, from.z - cr["pos"].z).length()
	return st == &"chase" or d <= float(CreatureTable.row(kind_of(cr))["ausweich_sicht"])

static func dodge_chance(cr: Dictionary) -> float:
	if test_dodge >= 0.0:
		return test_dodge
	var p := CreatureTable.dodge(kind_of(cr))
	if not is_giant(cr) and IslandEnemies.spec(cr.get("isle", &"heimat")) == &"nebel":
		p += IslandEnemies.MIST_DODGE   # T306: Moor weicht oefter aus (der Riese nicht: T437 0,05 bleibt)
	return p

## T161: Ausweichen ja/nein aus einem gemischten Beutel von 100 Losen je Kreatur (Anteil = Tabellenwert): ueber je 100 Pfeile genau die Quote, ohne
## lange Pech- oder Glueckssträhnen. Pruefstand (test_dodge): einfacher Wurf.
func _dodge_roll(cr: Dictionary) -> bool:
	var rng: RandomNumberGenerator = cr["rng"]
	var p := dodge_chance(cr)
	if test_dodge >= 0.0:
		return rng.randf() < p
	var bag: Array = cr.get("dbag", [])
	if bag.is_empty():
		var n := roundi(p * 100.0)
		for k in 100:
			bag.append(k < n)
		for k in range(99, 0, -1):   # Fisher-Yates mit dem Zufall der Kreatur
			var j := rng.randi_range(0, k)
			var tmp: bool = bag[k]
			bag[k] = bag[j]
			bag[j] = tmp
		cr["dbag"] = bag
	return bag.pop_back()

## T161: Seitwaertsschritt quer zur Schussrichtung (Seite zufaellig, sonst die andere). false, wenn beide Seiten versperrt sind (dann trifft der Pfeil).
func _dodge_step(cr: Dictionary, from: Vector3) -> bool:
	var to := Vector2(cr["pos"].x - from.x, cr["pos"].z - from.z)
	var side := Vector2(-to.y, to.x).normalized() if to.length() > 0.01 else Vector2.RIGHT
	var s := 1.0 if (cr["rng"] as RandomNumberGenerator).randf() < 0.5 else -1.0
	var yaw: float = cr["yaw"]
	for k in [s, -s]:
		if _walk(cr, atan2(side.y * k, side.x * k), DODGE_STEP):
			cr["yaw"] = yaw   # schaut weiter zum Schuetzen
			return true
	return false

## T161: Pfeiltreffer ohne Hub (der Schuetze entscheidet). Ausweichen (Chance je Art, nur wer den Schuetzen sieht, einmal je Pfeil) -> &"dodged", der
## Pfeil fliegt weiter. Sonst Schaden ohne Rueckstoss -> &"hit" / &"killed". Riese aus mehr als TH_MIN m getroffen: Felswurf auf den Schuetzen.
func arrow_hit(i: int, damage: float, from: Vector3) -> StringName:
	var cr := list[i]
	if damage <= 0 or cr["state"] == &"dead" or cr["state"] == &"hidden":
		return &""
	cr.erase("crowd")   # T358
	cr["front"] = true
	if sees_shooter(cr, from) and _dodge_roll(cr) and _dodge_step(cr, from):
		cr["dodges"] = int(cr.get("dodges", 0)) + 1
		dodged.emit(i)
		_sync()
		return &"dodged"
	if IslandEnemies.spec(cr.get("isle", &"heimat")) == &"stein":
		damage *= IslandEnemies.STONE_ARROW   # T306: Steinhaut - Pfeile halber Schaden (die Axt voll)
	var throw := is_giant(cr) and throw_ready(cr, from)
	if hit(i, damage, from, false, false):
		return &"killed"
	if throw:
		_start_throw(i, cr, from)
	provoke(i, from)   # T224
	return &"hit"

## T224: Treffer von `from` (Ort des Schuetzen beim Schuss): Kreatur i wird feindlich, unabhaengig von Sicht und Revier. Waechter: die ganze Gruppe
## (hit() hat sie schon geweckt). Ziel ist die letzte bekannte Stelle; ein weiterer Treffer setzt Ziel und Suche neu.
func provoke(i: int, from: Vector3) -> void:
	var cr := list[i]
	if not is_finite(from.x):
		return
	var goal := Vector2(from.x, from.z)
	if is_guard(cr):
		for k in guards_of(cr["site"]):
			_prov_set(list[k], goal)
		return
	_prov_set(cr, goal)

func _prov_set(cr: Dictionary, goal: Vector2) -> void:
	if is_eagle(cr):
		cr["dcd"] = 0.0   # T333: ein Pfeil reizt ihn - er stuerzt, sobald er darf
		return
	var st: StringName = cr["state"]
	if st == &"dead" or st == &"hidden" or st == &"dormant" or st == &"retreat" or st == &"flee":   # T312: wer flieht, laesst sich nicht reizen
		return
	cr["prov"] = goal
	cr["prov_s"] = -1.0       # unterwegs (>= 0: Restzeit der Suche)
	cr["prov_block"] = 0.0
	cr["prov_moved"] = 0.0    # Weg seit dem Reiz (Pruefstand: Leine)
	cr.erase("path")
	if cr["atk"] == &"" or cr["atk"] == &"throw":
		cr["state"] = &"chase"   # sofort (ein Pfeil betaeubt nicht mehr)

## T224: Gereizte Kreatur sieht den Spieler (normale Verfolgung): die letzte bekannte Stelle wandert mit. Verliert sie ihn, geht sie dorthin und sucht.
func _prov_seen(cr: Dictionary, ppos: Vector3) -> void:
	if cr.has("prov") and is_finite(ppos.x):
		cr["prov"] = Vector2(ppos.x, ppos.z)
		cr["prov_s"] = -1.0
		cr["prov_block"] = 0.0

func _prov_clear(cr: Dictionary) -> void:
	cr.erase("prov")
	cr.erase("prov_s")

## Reiz abgearbeitet: Leine erreicht oder Suche vorbei. Waechter: an der Grenze Rueckzug wie T201, sonst heim; ist keiner der Gruppe mehr gereizt und
## kein Spieler im Revier, ist die Gruppe wieder ruhig. Die anderen kehren heim (Standard-Kreatur: streift Richtung Heimat).
func _prov_end(cr: Dictionary, leash: bool) -> void:
	_prov_clear(cr)
	cr.erase("path")
	cr["gave_up"] = int(cr.get("gave_up", 0)) + 1
	var pos: Vector3 = cr["pos"]
	var home: Vector3 = cr["home"]
	if is_guard(cr):
		var g: Dictionary = guard_groups[cr["site"]]
		cr["state"] = &"retreat" if leash else &"return"
		cr["t"] = G_RETREAT_S
		cr["leash_home"] = true   # T254: Heimweg nach dem Reiz mit Rueckzugstempo (sonst > 25 s von der Leine)
		var inside: bool = is_finite(_ppos.x) and Vector2(_ppos.x - float(g["gx"]), _ppos.z - float(g["gz"])).length() <= G_AGGRO_R
		if not inside and not guards_of(cr["site"]).any(func(k): return list[k].has("prov")):
			g["aggro"] = false
			g["away"] = 0.0
		return
	if kind_of(cr) == &"":
		cr["state"] = &"patrol"
		cr["t"] = 3.0
		cr["yaw"] = atan2(home.z - pos.z, home.x - pos.x)
		return
	cr["state"] = &"return"

## Leine erreicht? Waechter: Abstand zur Ruinenmitte (wie T201), sonst zur Heimat.
func _prov_leash(cr: Dictionary) -> bool:
	var pos: Vector3 = cr["pos"]
	if is_guard(cr):
		var g: Dictionary = guard_groups[cr["site"]]
		return Vector2(pos.x - float(g["gx"]), pos.z - float(g["gz"])).length() >= G_AGGRO_R - G_EDGE
	var home: Vector3 = cr["home"]
	return Vector2(pos.x - home.x, pos.z - home.z).length() >= revier_r(cr) - PROV_LEASH

## T224: ein Schritt unter Reiz (vor dem Ruhen/Streifen, nach der normalen Verfolgung). false = kein Reiz.
func _prov_step(cr: Dictionary, dt: float, spd: float) -> bool:
	if not cr.has("prov"):
		return false
	cr["state"] = &"chase"
	if float(cr["prov_s"]) >= 0.0:   # suchen: auf der Stelle umsehen
		cr["prov_s"] = float(cr["prov_s"]) - dt
		cr["yaw"] = float(cr["yaw"]) + PROV_LOOK * dt
		if float(cr["prov_s"]) <= 1e-6:
			_prov_end(cr, false)
		return true
	var pos: Vector3 = cr["pos"]
	var goal: Vector2 = cr["prov"]
	var to := goal - Vector2(pos.x, pos.z)
	if to.length() <= PROV_REACHED:
		cr["prov_s"] = PROV_SEARCH_S
		return true
	var ang := to.angle()
	cr["yaw"] = ang
	var m0: float = cr["moved"]
	var moved := false
	for off in [0.0, 0.7, -0.7, 1.4, -1.4]:
		if _walk(cr, ang + off, spd * dt, goal):
			moved = true
			break
	var step: float = float(cr["moved"]) - m0
	cr["prov_moved"] = float(cr.get("prov_moved", 0.0)) + step
	if _prov_leash(cr):
		_prov_end(cr, true)   # Leine: nicht am Rand stehen bleiben
		return true
	cr["prov_block"] = 0.0 if moved and step > spd * dt * MIN_PROGRESS else float(cr["prov_block"]) + dt
	if float(cr["prov_block"]) >= PROV_BLOCK_S:
		cr["prov_s"] = PROV_SEARCH_S   # kein Weg (Wand, Wasser, Hang): hier suchen
	return true

## T161: Wirft der Riese auf einen Treffer von `from`? Abstand ueber TH_MIN bis TH_MAX, Pause TH_CD seit dem letzten Wurf, nicht schon im Wurf.
func throw_ready(cr: Dictionary, from: Vector3) -> bool:
	if not is_finite(from.x) or cr["atk"] == &"throw":
		return false
	var d := Vector2(from.x - cr["pos"].x, from.z - cr["pos"].z).length()
	return d > TH_MIN and d <= TH_MAX and clock >= float(cr.get("th_next", -1e9)) - 1e-6

func _start_throw(i: int, cr: Dictionary, from: Vector3) -> void:
	cr["atk"] = &"throw"
	cr["at"] = 0.0
	cr["state"] = &"chase"
	cr["thx"] = from.x
	cr["thz"] = from.z
	cr["th_next"] = clock + TH_CD
	cr["throws"] = int(cr.get("throws", 0)) + 1
	attack_started.emit(i)

## T161: Flugzeit des Felsens (die letzten Sekunden der Vorwarnung) fuer den Abstand Riese -> Ziel.
func throw_fly_s(cr: Dictionary) -> float:
	var d := Vector2(float(cr.get("thx", 0.0)) - cr["pos"].x, float(cr.get("thz", 0.0)) - cr["pos"].z).length()
	return clampf(TH_FLY_S * d / TH_MAX, 0.3, TH_WARN_S - 0.2)

## T165: Koerperfarbe einer Kreatur nach Art und Variante (wie im Koerper-Shader).
static func body_color(cr: Dictionary) -> Color:
	var c: Color = IslandEnemies.tint(CreatureTable.row(kind_of(cr))["farbe"], &"heimat" if is_crab(cr) or is_lizard(cr) or is_eagle(cr) else cr.get("isle", &"heimat"))   # T306: erst die Insel, dann die Variante (wie im Shader; Krabbe/Echse ohne Inselton)
	match int(cr.get("var", 1)):
		0:
			c = c.lerp(Color(0.62, 0.74, 0.52), 0.55)
		2:
			c = c.lerp(Color(0.42, 0.06, 0.05), 0.6)
		3:
			c = c.lerp(Color(0.02, 0.02, 0.025), 0.85)
	return c

## T165: Todeseffekt fuer Kreatur i an `pos` starten (Fusspunkt). Wuerfel aus dem Koerpervolumen, fester Zufall aus Index und Stelle.
func burst(i: int, pos: Vector3) -> void:
	var cr := list[i]
	var kind: StringName = kind_of(cr)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([i, roundi(pos.x * 10.0), roundi(pos.z * 10.0), 165])
	var h: float = CreatureTable.row(kind)["groesse"]
	var wid := 0.35 * (G_SCALE if kind == &"guard" else (GI_SCALE * 0.6 if kind == &"giant" else 1.0))
	var base := body_color(cr)
	var parts := []
	for k in FX_N:
		var a := rng.randf() * TAU
		var r := rng.randf() * wid
		var p0 := Vector3(cos(a) * r, rng.randf_range(0.15, 1.0) * h, sin(a) * r)
		var out := Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(0.5, 1.1) + Vector3(0, rng.randf_range(0.6, 1.4), 0)
		var shade := rng.randf_range(0.85, 1.15)
		parts.append({"p0": p0, "v": out, "s": rng.randf_range(FX_MIN, FX_MAX), "c": Color(base.r * shade, base.g * shade, base.b * shade)})
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	mm.mesh = bm
	mm.instance_count = FX_N
	var cubes := MultiMeshInstance3D.new()
	cubes.name = "DeathFx%d" % i
	cubes.multimesh = mm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 1.0
	cubes.material_override = m
	cubes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cubes.custom_aabb = AABB(Vector3(-6, -1, -6), Vector3(12, 12, 12))
	add_child(cubes)
	cubes.global_position = pos
	var sh := MeshInstance3D.new()
	sh.name = "DeathShadow%d" % i
	var cm := CylinderMesh.new()
	cm.top_radius = wid * 2.2
	cm.bottom_radius = wid * 2.2
	cm.height = 0.02
	cm.radial_segments = 24
	sh.mesh = cm
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0.02, 0.02, 0.03, 0.45)
	sh.material_override = sm
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sh)
	sh.global_position = pos + Vector3(0, 0.04, 0)
	var e := {"i": i, "origin": pos, "t": 0.0, "parts": parts, "cubes": cubes, "shadow": sh}
	fx.append(e)
	_fx_draw(e)

func _fx_draw(e: Dictionary) -> void:
	var u := clampf(float(e["t"]) / FX_S, 0.0, 1.0)
	var t: float = e["t"]
	if e["cubes"] != null:
		var mm: MultiMesh = (e["cubes"] as MultiMeshInstance3D).multimesh
		for k in FX_N:
			var pt: Dictionary = e["parts"][k]
			var p: Vector3 = pt["p0"] + pt["v"] * t
			var sz: float = float(pt["s"]) * (1.0 - u)
			mm.set_instance_transform(k, Transform3D(Basis.from_euler(Vector3(t * 3.0 + k, t * 2.0, 0)).scaled(Vector3.ONE * maxf(sz, 0.0001)), p))
			var c: Color = pt["c"]
			mm.set_instance_color(k, Color(c.r, c.g, c.b, 1.0 - u * u))
	if e["shadow"] != null:
		(e["shadow"].material_override as StandardMaterial3D).albedo_color.a = 0.45 * clampf(1.0 - t / FX_SHADOW_S, 0.0, 1.0)

## T165: Effekte fortschreiben; Wuerfel nach FX_S, Schatten nach FX_SHADOW_S entfernt.
func fx_step(dt: float) -> void:
	if fx.is_empty():
		return
	var keep: Array[Dictionary] = []
	for e in fx:
		e["t"] = float(e["t"]) + dt
		_fx_draw(e)
		if float(e["t"]) >= FX_S and e["cubes"] != null:
			(e["cubes"] as Node).queue_free()
			e["cubes"] = null
		if float(e["t"]) >= FX_SHADOW_S and e["shadow"] != null:
			(e["shadow"] as Node).queue_free()
			e["shadow"] = null
		if e["cubes"] != null or e["shadow"] != null:
			keep.append(e)
	fx = keep

## T165: Zahl der Effekt-Objekte (Wuerfel-Gruppen, Schatten) im Umkreis r um p (Pruefstand).
func fx_objects_near(p: Vector3, r: float) -> int:
	var n := 0
	for c in get_children():
		if (str(c.name).begins_with("DeathFx") or str(c.name).begins_with("DeathShadow")) and not c.is_queued_for_deletion() and (c as Node3D).global_position.distance_to(p) <= r + 0.1:
			n += 1
	return n

## Aufhellung 0..1 (1 = gerade getroffen) fuer das Zeichnen.
func flash_level(i: int) -> float:
	return clampf(float(list[i]["flash"]) / FLASH_S, 0.0, 1.0)

## Lebensanzeige sichtbar? (lebt und Spieler naeher als BAR_R)
func bar_visible(i: int) -> bool:
	return i < _bars.size() and _bars[i].visible

func _update_bars(ppos: Vector3) -> void:
	for i in list.size():
		if i >= _bars.size():
			break
		var cr := list[i]
		var b := _bars[i]
		var near: bool = cr["state"] != &"dead" and cr["state"] != &"hidden" and is_finite(ppos.x) and Vector2(ppos.x - cr["pos"].x, ppos.z - cr["pos"].z).length() <= BAR_R
		b.visible = near
		if near:
			var bh := 2.35
			match kind_of(cr):
				&"runner":
					bh = 1.5
				&"guard":
					bh = 2.35 * G_SCALE
				&"wolf", &"frostwolf":
					bh = 1.3
				&"alpha":
					bh = 1.6
				&"giant":
					bh = 2.35 * GI_SCALE
				&"crab":
					bh = 1.15
				&"lizard":
					bh = 0.9
				&"dragon":
					bh = 4.6
			b.scale = Vector3.ONE * (3.0 if kind_of(cr) == &"dragon" else 1.0)
			b.position = (cr["pos"] as Vector3) + Vector3(0, bh, 0)
			(b.material_override as ShaderMaterial).set_shader_parameter("frac", clampf(float(cr["hp"]) / maxf(max_hp(cr), float(cr.get("hp_top", 0.0))), 0.0, 1.0))

## T325: Verlangsamung laeuft ab; Nachbrennen (nur ohne Hub): +1 nach 2 s, ohne Betaeubung.
func effects_step(dt: float) -> void:
	for i in list.size():
		var cr := list[i]
		if cr.has("slow"):
			cr["slow"] = float(cr["slow"]) - dt
			if float(cr["slow"]) <= 0.0:
				cr.erase("slow")
		if not cr.has("burns"):
			continue
		var rest: Array = []
		for t: float in cr["burns"]:
			if t - dt > 1e-6:
				rest.append(t - dt)
			elif cr["state"] != &"dead":
				if float(cr["hp"]) > Veredelung.BURN_DMG:
					cr["hp"] -= Veredelung.BURN_DMG
					cr["flash"] = FLASH_S
					hit_landed.emit(i, false, cr["pos"])
				else:
					hit(i, float(cr["hp"]) * 4.0, Vector3(INF, 0, INF), false, false)   # toedlich: mit Tod, Beute, Effekt
		if rest.is_empty():
			cr.erase("burns")
		else:
			cr["burns"] = rest
		_update_bars(_ppos)

## Hieb des Spielers aus `origin` in Richtung `dir` (normiert): trifft die naechste Kreatur in REACH und im Winkel. Gibt deren Index oder -1.
func player_strike(origin: Vector3, dir: Vector3, damage: int) -> int:
	if damage <= 0:
		return -1   # leere Hand: kein Schaden
	var best := -1
	var best_d := REACH
	for i in list.size():
		var cr := list[i]
		if cr["state"] == &"dead" or cr["state"] == &"hidden":
			continue
		var ch := 0.8
		match kind_of(cr):
			&"runner", &"wolf", &"frostwolf":
				ch = 0.5
			&"alpha":
				ch = 0.62
			&"guard":
				ch = 1.1
			&"crab":
				ch = 0.4
			&"lizard":
				ch = 0.3
			&"eagle":
				ch = 0.3
			&"ember":
				ch = 0.55
			&"dragon":
				ch = 1.4
			&"giant":
				ch = 1.6   # Beine/Rumpf in Armhoehe (der Kopf ist weit oben)
		var c: Vector3 = (cr["pos"] as Vector3) + Vector3(0, ch, 0)
		var to := c - origin
		var d := to.length()
		if Dragon.is_dragon(cr):
			d = maxf(d - Dragon.BODY, 0.1)   # T335: der Hieb trifft die Flanke
		if d > best_d or d < 0.01:
			continue
		if to.normalized().dot(dir) < REACH_COS:
			continue
		if builder != null and not builder.sees_body(origin, cr["pos"], ch):
			continue   # T457: Scheibe, Wand, geschlossene Tuer oder Erde dazwischen - eine weiter entfernte, sichtbare Kreatur zaehlt
		best = i
		best_d = d
	if best >= 0:
		if hub_mode:
			strike_request.emit(best, damage)   # T133: der Hub entscheidet (Reichweite, Schaden) und verteilt HP und Erlegen an alle
		else:
			var before: float = list[best]["hp"]
			hit(best, damage, origin)
			if ember_blade and float(list[best]["hp"]) < before and list[best]["state"] != &"dead":   # T325: brennt nach
				(list[best].get_or_add("burns", []) as Array).append(Veredelung.BURN_S)
	return best

# ---------------------------------------------------------------- Zeichnen

## Netz je Art (T150/T151/T153): Art -> Name der MultiMesh-Instanz. Jede Instanz hat alle Indizes; was nicht ihre Art ist, steht mit Massstab 0.
const KIND_MESH := {&"": "Creatures", &"runner": "Runners", &"guard": "Guards", &"wolf": "Wolves", &"giant": "Giants", &"crab": "Crabs", &"frostwolf": "FrostWolves", &"alpha": "Alphas", &"lizard": "Lizards", &"lizard_open": "LizardsOpen", &"lizard_lurk": "LizardsLurk", &"eagle": "Eagles", &"eagle_fold": "EaglesFold", &"ember": "Embers", &"ember_hot": "EmbersHot", &"dragon": "Dragons", &"dragon_up": "DragonsUp", &"dragon_down": "DragonsDown"}
var _mms := {}   ## Art -> MultiMeshInstance3D
var _fire_marks := {}   ## T335: Index -> Feuerwarnung am Boden
var dragon_sign: Node3D   ## T335: Rauch und Glut ueber dem Krater
var _slot := {}  ## T257: Kreatur-Index -> Platz in der MultiMesh ihrer Art

## T257: MultiMesh und Platz, in dem Kreatur i gezeichnet wird.
func instance_of(i: int) -> Array:
	var k: StringName = kind_of(list[i]) if _mms.has(kind_of(list[i])) else &""
	return [(_mms[k] as MultiMeshInstance3D).multimesh, int(_slot[i])]
var _rings := {}   ## T153: Index eines Riesen -> Warnring am Boden (MeshInstance3D)
var fx: Array[Dictionary] = []   ## T165: laufende Todeseffekte {i, origin, t, parts, cubes: MultiMeshInstance3D, shadow: MeshInstance3D}
var _th_rings := {}   ## T161: Index eines Riesen -> Ring am Ziel des Felswurfs
var _rocks := {}      ## T161: Index eines Riesen -> Fels (in der Hand, dann im Flug)

static func _kind_mesh(kind: StringName) -> ArrayMesh:
	match kind:
		&"runner":
			return _runner_mesh()
		&"guard":
			return _guard_mesh()
		&"wolf", &"frostwolf", &"alpha":
			return _wolf_mesh()
		&"giant":
			return _giant_mesh()
		&"crab":
			return _crab_mesh()
		&"lizard":
			return _lizard_mesh(false)
		&"lizard_lurk":
			return _lizard_lurk_mesh()
		&"eagle":
			return _eagle_mesh(false)
		&"eagle_fold":
			return _eagle_mesh(true)
		&"dragon":
			return Dragon.mesh(0)
		&"dragon_up":
			return Dragon.mesh(1)
		&"dragon_down":
			return Dragon.mesh(-1)
		&"ember":
			return _ember_mesh(false)
		&"ember_hot":
			return _ember_mesh(true)
		&"lizard_open":
			return _lizard_mesh(true)
	return _mesh()

## T341: Formstufe gewechselt: neue Netze in die vorhandenen MultiMeshes, ab dem naechsten Bild sichtbar.
func apply_form_style() -> void:
	CreatureSurface.sync()
	for kind in _mms:
		((_mms[kind] as MultiMeshInstance3D).multimesh as MultiMesh).mesh = _kind_mesh(kind)

var objects: WorldObjects   ## T433: Weltobjekt-Register (die Welt setzt es vor der Erzeugung)
var seg_key := "0_0"

## Jede Kreatur der Liste als Objekt `creature` ins Register (State = derselbe Dictionary). Schluessel aus Art, Heimat und Zaehler (stabil bei gleichem Seed).
func register_all() -> void:
	if objects == null:
		return
	objects.clear(&"creature", seg_key)
	var seen := {}
	for cr in list:
		var h: Vector3 = cr["home"]
		var base := "%s_%d_%d" % [kind_of(cr), roundi(h.x), roundi(h.z)]
		var n: int = int(seen.get(base, 0))
		seen[base] = n + 1
		if not cr.has("hp0"):
			cr["hp0"] = float(cr["hp"])
		objects.spawn_ref(&"creature", seg_key, h, cr, "%s_%d" % [base, n])

func _rebuild() -> void:
	register_all()
	for k in _mms:
		(_mms[k] as Node).queue_free()
	_mms.clear()
	# T257: je Art nur ihre eigenen Kreaturen (Platz = _slot[i]). Vorher hatte jede Art-MultiMesh alle Kreaturen, fremde auf Massstab 0:
	# 5 Arten x 27 = 135 Instanzen statt 27, seit T255 (runde Kaesten) ~145 000 statt ~30 000 Dreiecke je Bild.
	_slot.clear()
	var per_kind := {}
	for kind: StringName in KIND_MESH:
		per_kind[kind] = 0
	for i in list.size():
		var k: StringName = kind_of(list[i])
		if not per_kind.has(k):
			k = &""
		_slot[i] = per_kind[k]
		per_kind[k] = int(per_kind[k]) + 1
	for kind: StringName in KIND_MESH:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _kind_mesh(kind)
		mm.use_custom_data = true
		mm.instance_count = per_kind[kind]
		var inst := MultiMeshInstance3D.new()
		inst.name = KIND_MESH[kind]
		inst.multimesh = mm
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
		add_child(inst)
		_mms[kind] = inst
	for extra: StringName in [&"lizard_open", &"lizard_lurk"]:   # T332: weitere Netze (Maul auf, getaucht), gleiche Plaetze
		(_mms[extra] as MultiMeshInstance3D).multimesh.instance_count = int(per_kind[&"lizard"])
	(_mms[&"eagle_fold"] as MultiMeshInstance3D).multimesh.instance_count = int(per_kind[&"eagle"])   # T333
	(_mms[&"ember_hot"] as MultiMeshInstance3D).multimesh.instance_count = int(per_kind[&"ember"])   # T334
	for extra: StringName in [&"dragon_up", &"dragon_down"]:   # T335: Fluegelschlag
		(_mms[extra] as MultiMeshInstance3D).multimesh.instance_count = int(per_kind[&"dragon"])
	for k in _fire_marks:
		(_fire_marks[k] as Node).queue_free()
	_fire_marks.clear()
	for i in list.size():
		if Dragon.is_dragon(list[i]):
			_fire_marks[i] = _ring_node(Dragon.FIRE_R)
	for l in _em_lights:
		l.queue_free()
	_em_lights.clear()
	for k in int(per_kind[&"ember"]):
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.5, 0.15)
		lamp.omni_range = EM_LIGHT_R
		lamp.light_energy = 2.0
		lamp.visible = false
		add_child(lamp)
		_em_lights.append(lamp)
	_mi = _mms[&""]
	_mr = _mms[&"runner"]
	_mg = _mms[&"guard"]
	for k in _rings:
		(_rings[k] as Node).queue_free()
	_rings.clear()
	for k in _th_rings:
		(_th_rings[k] as Node).queue_free()
		(_rocks[k] as Node).queue_free()
	_th_rings.clear()
	_rocks.clear()
	for i in list.size():   # T153: Warnring je Riese (Vorwarnung vor dem Flaechenschlag); T161: Ring und Fels des Wurfs
		if is_giant(list[i]):
			_rings[i] = _ring_node()
			_th_rings[i] = _ring_node(TH_R)
			_rocks[i] = _rock_node()
	for b in _bars:
		b.queue_free()
	_bars.clear()
	for i in list.size():
		var q := QuadMesh.new()
		q.size = Vector2(BAR_W, BAR_H)
		var bi := MeshInstance3D.new()
		bi.name = "Bar%d" % i
		bi.mesh = q
		var sm := ShaderMaterial.new()
		sm.shader = _bar_shader()
		sm.set_shader_parameter("segs", minf(float(max_hp(list[i])) / 2.0, 20.0))   # ein Abschnitt = ein Axttreffer (T335: hoechstens 20)
		bi.material_override = sm
		bi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bi.visible = false
		add_child(bi)
		_bars.append(bi)
	_sync()

## T306: Moor-Nebel - nachts erst ab MIST_R (8 m) sichtbar (versteckt wie ein toter Koerper; Hub und Client gleich, nur Darstellung).
func misted(cr: Dictionary) -> bool:
	if IslandEnemies.spec(cr.get("isle", &"heimat")) != &"nebel" or night < NIGHT_ACTIVE or not is_finite(_ppos.x):
		return false
	var pos: Vector3 = cr["pos"]
	return Vector2(pos.x - _ppos.x, pos.z - _ppos.z).length() > IslandEnemies.MIST_R

func _sync() -> void:
	if _mi == null:
		return
	var zero := Basis.IDENTITY.scaled(Vector3.ZERO)
	for i in list.size():
		var cr := list[i]
		var tint: int = 0 if is_crab(cr) or is_lizard(cr) or is_eagle(cr) or is_ember(cr) else IslandEnemies.index(cr.get("isle", &"heimat"))   # T330/T332: Krabbe und Echse behalten ihre Eigenfarbe (Panzerplatte bzw. Tarngruen und roter Rachen)
		var fl := Color(clampf(float(cr["flash"]) / FLASH_S, 0.0, 1.0), float(cr.get("var", 1)) / 3.0, float(tint) / 8.0, 0)   # x Aufblitzen, y Variante (T154), z Inseltyp (T306)
		var hidden := Transform3D(zero, cr["pos"])
		var kind_i: StringName = kind_of(cr) if _mms.has(kind_of(cr)) else &""
		var mmk: MultiMesh = (_mms[kind_i] as MultiMeshInstance3D).multimesh
		var si: int = _slot[i]
		mmk.set_instance_custom_data(si, fl)
		mmk.set_instance_transform(si, hidden)
		if kind_i == &"ember":
			var mh: MultiMesh = (_mms[&"ember_hot"] as MultiMeshInstance3D).multimesh
			mh.set_instance_custom_data(si, fl)
			mh.set_instance_transform(si, hidden)
			_em_lights[si].visible = false
		if kind_i == &"eagle":
			var mf: MultiMesh = (_mms[&"eagle_fold"] as MultiMeshInstance3D).multimesh
			mf.set_instance_custom_data(si, fl)
			mf.set_instance_transform(si, hidden)
		if kind_i == &"lizard":
			for extra: StringName in [&"lizard_open", &"lizard_lurk"]:
				var mo: MultiMesh = (_mms[extra] as MultiMeshInstance3D).multimesh
				mo.set_instance_custom_data(si, fl)
				mo.set_instance_transform(si, hidden)
		if kind_i == &"dragon":
			if dragon_sign != null:
				dragon_sign.visible = cr["state"] != &"dead"
			for extra: StringName in [&"dragon_up", &"dragon_down"]:
				var md: MultiMesh = (_mms[extra] as MultiMeshInstance3D).multimesh
				md.set_instance_custom_data(si, fl)
				md.set_instance_transform(si, hidden)
			_update_fire(i, cr)
		if _rings.has(i):
			_update_ring(i, cr)
			_update_throw(i, cr)
		if cr["state"] == &"dead" or cr["state"] == &"hidden" or misted(cr):
			continue
		var ang: float = cr["yaw"]
		var theta := atan2(-cos(ang), -sin(ang))
		match kind_i:
			&"runner":
				var squash := 1.0
				var lift := 0.0
				var rlean := 0.0
				match cr["atk"]:
					&"windup":   # T163: tiefer geduckt und nach hinten gelehnt, Innehalten vor dem Sprung
						var kr := windup_k(float(cr["at"]), R_WINDUP_S)
						squash = lerpf(1.0, 0.55, kr)
						rlean = 0.3 * kr
					&"jump":
						var jt := clampf(float(cr["at"]) / R_JUMP_S, 0.0, 1.0)
						lift = R_JUMP_ARC * 4.0 * jt * (1.0 - jt)
						squash = 1.12
					&"recover":
						squash = lerpf(0.8, 1.0, clampf(float(cr["at"]) / R_RECOVER_S, 0.0, 1.0))
				mmk.set_instance_transform(si, Transform3D(Basis(Vector3.UP, theta) * Basis(Vector3.RIGHT, rlean) * Basis.from_scale(Vector3(1.0, squash, 1.0)), (cr["pos"] as Vector3) + Vector3(0, lift, 0)))
			&"guard":   # T151: reglos (dormant/idle) ohne Wiegen, im Angriff dieselbe Ausholbewegung wie die Nachtkreatur
				var pose := attack_pose(i)
				var gs := 1.0 if cr["state"] != &"dormant" else 0.96   # schlafend etwas in sich gesunken
				mmk.set_instance_transform(si, Transform3D(Basis(Vector3.UP, theta) * Basis(Vector3.RIGHT, pose.x * 0.6) * Basis.from_scale(Vector3(G_SCALE, G_SCALE * gs * (1.0 + pose.y), G_SCALE)), cr["pos"]))
			&"wolf", &"frostwolf", &"alpha":   # T153: duckt sich beim Ausholen, schnellt beim Biss vor; T331: Leitwolf groesser
				var duck := 1.0
				var lunge := 0.0
				var wlean := 0.0
				match cr["atk"]:
					&"windup":   # T163: tiefer geduckt, Kopf hoch und zurueck, Innehalten vor dem Biss
						var kwf := windup_k(float(cr["at"]), W_WINDUP_S)
						duck = lerpf(1.0, 0.62, kwf)
						wlean = 0.28 * kwf
						lunge = -0.15 * kwf
					&"strike":
						lunge = 0.35
				var fwd := Vector3(cos(ang), 0, sin(ang)) * lunge
				var big: float = ALPHA_SCALE if kind_i == &"alpha" else 1.0
				mmk.set_instance_transform(si, Transform3D(Basis(Vector3.UP, theta) * Basis(Vector3.RIGHT, wlean) * Basis.from_scale(Vector3(big, big * duck, big)), (cr["pos"] as Vector3) + fwd))
			&"lizard":   # T332: lauernd nur Augen und Ruecken (eigenes Netz auf der Wasserlinie), beim Schnappen Maul auf
				var at3: Vector3 = cr["pos"]
				var surf: float = terrain.water_surface_at(at3.x, at3.z) if terrain != null else -1e9
				var mm3: MultiMesh = mmk
				if cr["state"] in [&"rest", &"patrol"] and surf - terrain.height_at(at3.x, at3.z) > 0.2 and at3.y < surf:
					mm3 = (_mms[&"lizard_lurk"] as MultiMeshInstance3D).multimesh
					at3.y = surf
				elif cr["atk"] in [&"windup", &"strike"]:
					mm3 = (_mms[&"lizard_open"] as MultiMeshInstance3D).multimesh
				var snap := 0.35 if cr["atk"] == &"strike" else 0.0
				mm3.set_instance_transform(si, Transform3D(Basis(Vector3.UP, theta), at3 + Vector3(cos(ang), 0, sin(ang)) * snap))
			&"ember":   # T334: beim Aufgluehen heller und groesser, die Lampe mit
				var hot: bool = cr["atk"] in [&"windup", &"strike"]
				var em: MultiMesh = (_mms[&"ember_hot"] as MultiMeshInstance3D).multimesh if hot else mmk
				var swell := 1.0 + 0.35 * clampf(float(cr["at"]) / EM_WINDUP_S, 0.0, 1.0) if cr["atk"] == &"windup" else 1.0
				em.set_instance_transform(si, Transform3D(Basis(Vector3.UP, theta).scaled(Vector3.ONE * swell), cr["pos"]))
				_em_lights[si].visible = true
				_em_lights[si].position = (cr["pos"] as Vector3) + Vector3(0, 0.6, 0)
				_em_lights[si].light_energy = 4.0 if hot else 2.0
			&"eagle":   # T333: beim Schrei und im Sturz die Fluegel angelegt
				var wm: MultiMesh = (_mms[&"eagle_fold"] as MultiMeshInstance3D).multimesh if cr["atk"] in [&"windup", &"dive"] else mmk
				wm.set_instance_transform(si, Transform3D(Basis(Vector3.UP, theta), cr["pos"]))
			&"dragon":   # T335: am Boden angelegte Fluegel, in der Luft Schlag
				var dm: MultiMesh = mmk
				if float(cr.get("alt", 0.0)) > 0.3:
					dm = (_mms[&"dragon_up" if fmod(Time.get_ticks_msec() / 1000.0, 0.8) < 0.4 else &"dragon_down"] as MultiMeshInstance3D).multimesh
				dm.set_instance_transform(si, Transform3D(Basis(Vector3.UP, theta), cr["pos"]))
			&"crab":   # T330: Panzer nach vorn; schaukelt im Seitwaertsgang, duckt sich beim Ausholen und stoesst mit den Zangen vor
				var rock := sin(float(cr["moved"]) * 14.0) * 0.07
				var duck := 1.0
				var lunge := 0.0
				match cr["atk"]:
					&"windup":
						var kc := windup_k(float(cr["at"]), WINDUP_S)
						duck = lerpf(1.0, 0.7, kc)
						lunge = -0.12 * kc
					&"strike":
						lunge = 0.3
				var push := Vector3(cos(ang), 0, sin(ang)) * lunge
				mmk.set_instance_transform(si, Transform3D(Basis(Vector3.UP, theta) * Basis(Vector3.BACK, rock) * Basis.from_scale(Vector3(1.0, duck, 1.0)), (cr["pos"] as Vector3) + push))
			&"giant":   # T153: hebt die Arme waehrend der Vorwarnung (Streckung nach oben), schlaegt dann nach vorn
				var up := 0.0
				var lean := 0.0
				match cr["atk"]:
					&"windup":   # T163: weiter nach hinten, hoeher, Innehalten am Umkehrpunkt
						var k := windup_k(float(cr["at"]), GI_WARN_S)
						up = 0.2 * k
						lean = 0.45 * k
					&"strike":
						lean = -0.35
					&"throw":   # T161: Fels ueber den Kopf, beim Abwurf nach vorn
						var rel := TH_WARN_S - throw_fly_s(cr)
						if float(cr["at"]) < rel:
							var k2 := clampf(float(cr["at"]) / rel, 0.0, 1.0)
							up = 0.12 * k2
							lean = 0.3 * k2
						else:
							lean = -0.3
				mmk.set_instance_transform(si, Transform3D(Basis(Vector3.UP, theta) * Basis(Vector3.RIGHT, lean) * Basis.from_scale(Vector3(GI_SCALE, GI_SCALE * (1.0 + up), GI_SCALE)), cr["pos"]))
			_:
				var sway := sin(float(Time.get_ticks_msec()) * 0.004 + float(i)) * 0.04 if cr["state"] == &"patrol" or cr["state"] == &"chase" else 0.0
				var pose2 := attack_pose(i)
				mmk.set_instance_transform(si, Transform3D(Basis(Vector3.UP, theta) * Basis(Vector3.BACK, sway) * Basis(Vector3.RIGHT, pose2.x) * Basis.from_scale(Vector3(1.0, 1.0 + pose2.y, 1.0)), cr["pos"]))

## T153: Schattenwolf: schlanker, dunkler Vierbeiner, Kopf vorn (-Z), blaue Augen.
static func _wolf_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var fur := Color(0.10, 0.10, 0.14)
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.62, 0.05), Vector3(0.36, 0.38, 1.1), fur)
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.78, -0.62), Vector3(0.28, 0.3, 0.36), fur.lightened(0.05))   # Kopf
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.7, -0.86), Vector3(0.16, 0.14, 0.2), fur)                      # Schnauze
	for ex in [-0.09, 0.09]:
		CreatureSurface.part(v, n, c, ix, Vector3(ex, 0.98, -0.6), Vector3(0.06, 0.12, 0.05), fur)               # Ohren
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.70, 0.74), Vector3(0.17, 0.17, 0.36), fur, Basis(Vector3.RIGHT, 0.35))   # T168: buschiger Schwanz
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.60, 0.93), Vector3(0.13, 0.13, 0.15), fur.lightened(0.08), Basis(Vector3.RIGHT, 0.5))   # Schwanzspitze
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.79, -0.40), Vector3(0.40, 0.40, 0.17), fur.lightened(0.03))      # T168: Halskrause
	for fx in [-0.045, 0.045]:
		CreatureSurface.part(v, n, c, ix, Vector3(fx, 0.615, -0.935), Vector3(0.025, 0.05, 0.025), Color(0.85, 0.83, 0.76))   # T168: Fangzaehne
	for lx in [-0.13, 0.13]:
		for lz in [-0.35, 0.42]:
			CreatureSurface.part(v, n, c, ix, Vector3(lx, 0.22, lz), Vector3(0.1, 0.44, 0.1), fur.darkened(0.2))
	return _two_surface_mesh(v, n, c, ix, [Vector3(-0.07, 0.84, -0.8), Vector3(0.07, 0.84, -0.8)], Vector3(0.05, 0.04, 0.03), Color(0.45, 0.7, 1.0), &"wolf")

## T332: Sumpfechse: lang und flach, Kopf vorn (-Z) mit Augen obenauf, Rueckenkamm; `open` = Oberkiefer hochgeklappt, heller Rachen.
static func _lizard_mesh(open: bool) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var skin := Color(0.24, 0.32, 0.12)
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.23, 0.1), Vector3(0.52, 0.24, 1.1), skin)                    # Rumpf
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.20, 0.92), Vector3(0.24, 0.16, 0.6), skin.darkened(0.15))    # Schwanz
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.16, 1.35), Vector3(0.12, 0.09, 0.34), skin.darkened(0.25))
	for z in [-0.2, 0.1, 0.4]:
		CreatureSurface.part(v, n, c, ix, Vector3(0, 0.40, z), Vector3(0.10, 0.12, 0.18), skin.lightened(0.15))   # Rueckenkamm
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.16, -0.72), Vector3(0.34, 0.10, 0.56), skin.darkened(0.1))   # Unterkiefer
	var up := Basis(Vector3.RIGHT, 0.75) if open else Basis.IDENTITY
	var hinge := Vector3(0, 0.24, -0.48)
	CreatureSurface.part(v, n, c, ix, hinge + up * Vector3(0, 0.03, -0.26), Vector3(0.36, 0.13, 0.54), skin, up)   # Oberkiefer
	if open:
		var red := Color(0.80, 0.16, 0.14)
		CreatureSurface.part(v, n, c, ix, Vector3(0, 0.23, -0.72), Vector3(0.30, 0.04, 0.50), red)                        # Rachen: Zunge
		CreatureSurface.part(v, n, c, ix, hinge + up * Vector3(0, -0.045, -0.26), Vector3(0.30, 0.04, 0.50), red, up)     # Rachen: Gaumen
		for sx in [-0.13, 0.13]:
			for z in [-0.92, -0.74, -0.58]:
				CreatureSurface.part(v, n, c, ix, Vector3(sx, 0.25, z), Vector3(0.04, 0.08, 0.04), Color(0.92, 0.9, 0.82))
	for lx in [-0.34, 0.34]:
		for lz in [-0.25, 0.5]:
			CreatureSurface.part(v, n, c, ix, Vector3(lx, 0.09, lz), Vector3(0.2, 0.18, 0.16), skin.darkened(0.2))
	var eyes := [hinge + up * Vector3(-0.12, 0.15, -0.04), hinge + up * Vector3(0.12, 0.15, -0.04)]
	return _two_surface_mesh(v, n, c, ix, eyes, Vector3(0.09, 0.09, 0.09), Color(1.0, 0.82, 0.15), &"lizard")

## T332: getaucht: nur Augen (mit Stirn) und Rueckenkamm, y = 0 ist die Wasserlinie (nichts darunter, sonst zeichnet der Uferschaum den Koerper nach).
static func _lizard_lurk_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var skin := Color(0.24, 0.32, 0.12)
	for z in [-0.2, 0.1, 0.4]:
		CreatureSurface.part(v, n, c, ix, Vector3(0, 0.03, z), Vector3(0.10, 0.06, 0.18), skin.lightened(0.1))
	for sx in [-0.12, 0.12]:
		CreatureSurface.part(v, n, c, ix, Vector3(sx, 0.025, -0.52), Vector3(0.11, 0.05, 0.13), skin)
	return _two_surface_mesh(v, n, c, ix, [Vector3(-0.12, 0.09, -0.53), Vector3(0.12, 0.09, -0.53)], Vector3(0.08, 0.08, 0.08), Color(1.0, 0.82, 0.15), &"lizard")

## T334: Glutgeist: schwebender Flammenkoerper ohne Beine - Kern, Zipfel nach unten, Flammenzungen oben; `hot` = gelbweiss gluehend.
static func _ember_mesh(hot: bool) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var core := Color(1.0, 0.80, 0.22) if hot else Color(1.0, 0.36, 0.03)
	var tip := Color(1.0, 0.55, 0.06) if hot else Color(0.70, 0.11, 0.02)
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.55, 0), Vector3(0.50, 0.50, 0.42), core)
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.22, 0), Vector3(0.30, 0.22, 0.26), core.lerp(tip, 0.5))
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.04, 0.02), Vector3(0.14, 0.14, 0.12), tip)
	for o in [Vector3(-0.17, 0.92, 0.02), Vector3(0.05, 1.04, -0.03), Vector3(0.19, 0.88, 0.05)]:
		CreatureSurface.part(v, n, c, ix, o, Vector3(0.12, 0.30, 0.12), tip)
	for sx in [-0.34, 0.34]:
		CreatureSurface.part(v, n, c, ix, Vector3(sx, 0.52, 0), Vector3(0.14, 0.14, 0.14), tip)
	return _two_surface_mesh(v, n, c, ix, [Vector3(-0.12, 0.62, -0.22), Vector3(0.12, 0.62, -0.22)], Vector3(0.10, 0.08, 0.05), Color(1.0, 1.0, 0.85), &"ember")

## T333: Klippenadler: Rumpf, weisser Kopf mit gelbem Schnabel, Schwanz; Fluegel weit (2,2 m) oder angelegt.
static func _eagle_mesh(folded: bool) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var brown := Color(0.34, 0.24, 0.14)
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.3, 0.05), Vector3(0.30, 0.28, 0.66), brown)                          # Rumpf
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.44, -0.36), Vector3(0.22, 0.20, 0.22), Color(0.92, 0.90, 0.84))      # Kopf
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.40, -0.52), Vector3(0.08, 0.08, 0.14), Color(0.96, 0.74, 0.12))      # Schnabel
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.30, 0.52), Vector3(0.36, 0.06, 0.34), brown.darkened(0.25))          # Schwanz
	for sx in [-1.0, 1.0]:
		if folded:
			CreatureSurface.part(v, n, c, ix, Vector3(0.19 * sx, 0.36, 0.22), Vector3(0.10, 0.20, 0.70), brown.darkened(0.15))
		else:
			CreatureSurface.part(v, n, c, ix, Vector3(0.48 * sx, 0.36, 0.0), Vector3(0.66, 0.07, 0.42), brown.darkened(0.1))
			CreatureSurface.part(v, n, c, ix, Vector3(0.98 * sx, 0.40, 0.08), Vector3(0.36, 0.05, 0.28), brown.darkened(0.3))
	for lx in [-0.08, 0.08]:
		CreatureSurface.part(v, n, c, ix, Vector3(lx, 0.09, 0.08), Vector3(0.06, 0.16, 0.08), Color(0.96, 0.74, 0.12))   # Faenge
	return _two_surface_mesh(v, n, c, ix, [Vector3(-0.11, 0.47, -0.42), Vector3(0.11, 0.47, -0.42)], Vector3(0.04, 0.05, 0.05), Color(1.0, 0.85, 0.2), &"eagle")

## T330: Krabbenpanzer: breit und flach, vorn (-Z) der graue Panzerschild und zwei Zangen, seitlich sechs Beine, Stielaugen. Hinten weiche, dunkle Haut.
static func _crab_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var shell := Color(0.72, 0.30, 0.16)
	var plate := Color(0.46, 0.52, 0.58)   # schiefergrau: hebt sich auch im Gegenlicht vom roten Ruecken ab
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.34, 0.02), Vector3(0.86, 0.26, 0.56), shell)                      # Ruecken
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.30, 0.34), Vector3(0.50, 0.18, 0.16), shell.darkened(0.45))       # weiches Hinterteil
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.38, -0.34), Vector3(1.00, 0.42, 0.14), plate)                      # Panzerschild vorn
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.62, -0.33), Vector3(0.56, 0.08, 0.12), plate.darkened(0.12))       # Wulst
	for sx in [-1.0, 1.0]:
		CreatureSurface.part(v, n, c, ix, Vector3(sx * 0.56, 0.30, -0.42), Vector3(0.16, 0.14, 0.34), shell, Basis(Vector3.UP, sx * -0.35))   # Zangenarm
		CreatureSurface.part(v, n, c, ix, Vector3(sx * 0.58, 0.36, -0.68), Vector3(0.24, 0.10, 0.24), shell.lightened(0.1))                  # obere Backe
		CreatureSurface.part(v, n, c, ix, Vector3(sx * 0.56, 0.22, -0.68), Vector3(0.18, 0.07, 0.22), plate.darkened(0.2))                   # untere Backe
		CreatureSurface.part(v, n, c, ix, Vector3(sx * 0.12, 0.70, -0.30), Vector3(0.05, 0.14, 0.05), shell.darkened(0.2))                   # Augenstiel
		for lz in [-0.14, 0.08, 0.28]:
			CreatureSurface.part(v, n, c, ix, Vector3(sx * 0.56, 0.28, lz), Vector3(0.34, 0.08, 0.09), shell.darkened(0.15), Basis(Vector3.BACK, sx * -0.45))
			CreatureSurface.part(v, n, c, ix, Vector3(sx * 0.74, 0.12, lz), Vector3(0.08, 0.26, 0.08), shell.darkened(0.3), Basis(Vector3.BACK, sx * 0.25))
	return _two_surface_mesh(v, n, c, ix, [Vector3(-0.12, 0.79, -0.31), Vector3(0.12, 0.79, -0.31)], Vector3(0.07, 0.07, 0.07), Color(0.05, 0.05, 0.06), &"crab")

## T153: Bergriese: grosse Gestalt aus Fels und Erde (Mass vor GI_SCALE), Arme lang, Augen gluehen orange.
static func _giant_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var rock := Color(0.38, 0.33, 0.28)
	CreatureSurface.part(v, n, c, ix, Vector3(0, 1.05, 0), Vector3(1.0, 1.1, 0.7), rock)
	CreatureSurface.part(v, n, c, ix, Vector3(0, 1.72, -0.05), Vector3(0.5, 0.42, 0.48), rock.darkened(0.1))
	CreatureSurface.part(v, n, c, ix, Vector3(0, 1.5, 0.08), Vector3(1.3, 0.3, 0.75), Color(0.30, 0.36, 0.22))   # bemooste Schultern
	for ax in [-0.78, 0.78]:
		CreatureSurface.part(v, n, c, ix, Vector3(ax, 0.9, 0.0), Vector3(0.3, 1.3, 0.34), rock.darkened(0.05))
	for lx in [-0.26, 0.26]:
		CreatureSurface.part(v, n, c, ix, Vector3(lx, 0.27, 0.0), Vector3(0.36, 0.54, 0.4), rock.darkened(0.2))
	CreatureSurface.part(v, n, c, ix, Vector3(0, 1.72, 0.30), Vector3(0.74, 0.42, 0.44), rock.darkened(0.06), Basis(Vector3.RIGHT, 0.25))   # T168: Buckel
	for ax in [-0.78, 0.78]:
		CreatureSurface.part(v, n, c, ix, Vector3(ax, 0.20, -0.03), Vector3(0.46, 0.38, 0.48), rock.darkened(0.15))   # T168: grosse Faeuste
	return _two_surface_mesh(v, n, c, ix, [Vector3(-0.12, 1.78, -0.3), Vector3(0.12, 1.78, -0.3)], Vector3(0.09, 0.06, 0.04), Color(1.0, 0.55, 0.15), &"giant")

## Koerper (Body-Shader, Aufblitzen) + leuchtende Augen (unbeleuchtet) als zweite Flaeche.
static func _two_surface_mesh(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, ix: PackedInt32Array, eyes: Array, eye_s: Vector3, eye_c: Color, kind: StringName = &"base") -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, _body_material(kind))
	var ev := PackedVector3Array()
	var en := PackedVector3Array()
	var ec := PackedColorArray()
	var ei := PackedInt32Array()
	for e in eyes:
		Ruins._add_rbox(ev, en, ec, ei, e, eye_s, eye_c)
	var arr2 := []
	arr2.resize(Mesh.ARRAY_MAX)
	arr2[Mesh.ARRAY_VERTEX] = ev
	arr2[Mesh.ARRAY_NORMAL] = en
	arr2[Mesh.ARRAY_COLOR] = ec
	arr2[Mesh.ARRAY_INDEX] = ei
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr2)
	m.surface_set_material(1, _eye_material())
	return m

## T153: Warnring des Riesen: flache Scheibe mit GI_SLAM_R, rot, durchscheinend; waehrend der Vorwarnung sichtbar und kraeftiger werdend.
## T162: Warnring als schmale Linie (RING_W) ohne Flaeche, die dem Gelaende folgt (Punkte auf Bodenhoehe + RING_LIFT, kein Schweben ueber Kanten),
## Tiefentest an (verschwindet hinter Kuppen), Deckkraft RING_A0 -> RING_A1 ueber die Vorwarnung (stetig, kein Pulsieren). Radius = Mittellinie.
const RING_W := 0.3
const RING_LIFT := 0.06
const RING_SEGS := 96
const RING_A0 := 0.22
const RING_A1 := 0.35

func _ring_node(r: float = GI_SLAM_R) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.set_meta("r", r)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(0.85, 0.12, 0.06, RING_A0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi

## Ringnetz um `c` (Weltkoordinaten in xz) auf dem Gelaende; der Knoten steht im Ursprung. Nur neu gebaut, wenn sich die Mitte bewegt hat.
func _place_ring(mi: MeshInstance3D, c: Vector3) -> void:
	var key := Vector2(c.x, c.z)
	if mi.has_meta("c") and (mi.get_meta("c") as Vector2).distance_to(key) < 0.05:
		return
	mi.set_meta("c", key)
	var r: float = mi.get_meta("r")
	var v := PackedVector3Array()
	var ix := PackedInt32Array()
	for k in RING_SEGS + 1:
		var a := float(k) / RING_SEGS * TAU
		var d := Vector2(cos(a), sin(a))
		for rr in [r - RING_W * 0.5, r + RING_W * 0.5]:
			var q: Vector2 = key + d * float(rr)
			v.append(Vector3(q.x, terrain.height_at(q.x, q.y) + RING_LIFT, q.y))
		if k > 0:
			var i0 := (k - 1) * 2
			ix.append_array(PackedInt32Array([i0, i0 + 1, i0 + 2, i0 + 1, i0 + 3, i0 + 2]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = ix
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mi.mesh = am
	mi.global_transform = Transform3D.IDENTITY

func _ring_alpha(mi: MeshInstance3D, k: float) -> void:
	(mi.material_override as StandardMaterial3D).albedo_color = Color(0.85, 0.12, 0.06, lerpf(RING_A0, RING_A1, clampf(k, 0.0, 1.0)))

## T162: Radius (Mittellinie) und groesste Deckkraft des Warnrings eines Riesen (Pruefstand).
func ring_info(i: int) -> Dictionary:
	var mi: MeshInstance3D = _rings[i]
	return {"r": float(mi.get_meta("r")), "alpha": (mi.material_override as StandardMaterial3D).albedo_color.a, "a_max": RING_A1, "w": RING_W}

func _update_ring(i: int, cr: Dictionary) -> void:
	var mi: MeshInstance3D = _rings[i]
	var on: bool = cr["atk"] == &"windup" and cr["state"] != &"dead"
	mi.visible = on
	if on:
		_place_ring(mi, cr["pos"])
		_ring_alpha(mi, float(cr["at"]) / GI_WARN_S)

func _rock_node() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.55
	sm.height = 0.9
	sm.radial_segments = 8
	sm.rings = 4
	mi.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.42, 0.40, 0.37)
	m.roughness = 1.0
	mi.material_override = m
	mi.visible = false
	add_child(mi)
	return mi

## T161: Wurf anzeigen: Ring am Ziel waehrend der ganzen Vorwarnung, Fels erst ueber dem Kopf, dann im Bogen zum Ziel (Einschlag am Ende).
func _update_throw(i: int, cr: Dictionary) -> void:
	var ring: MeshInstance3D = _th_rings[i]
	var rock: MeshInstance3D = _rocks[i]
	var on: bool = cr["atk"] == &"throw" and cr["state"] != &"dead" and cr.has("thx")
	ring.visible = on
	rock.visible = on
	if not on:
		return
	var at: float = cr["at"]
	var tp := Vector3(float(cr["thx"]), 0.0, float(cr["thz"]))
	tp.y = terrain.height_at(tp.x, tp.z)
	_place_ring(ring, tp)
	_ring_alpha(ring, at / TH_WARN_S)
	var fly := throw_fly_s(cr)
	var hand := (cr["pos"] as Vector3) + Vector3(0, 2.35 * GI_SCALE + 0.4, 0)
	var u := clampf((at - (TH_WARN_S - fly)) / fly, 0.0, 1.0)
	var p := hand.lerp(tp + Vector3(0, 0.4, 0), u)
	p.y += 4.0 * u * (1.0 - u) * 3.0
	rock.global_position = p

## T161: Ziel und Fortschritt des Felswurfs (Pruefstand): {on, x, z, at, ring}.
func throw_state(i: int) -> Dictionary:
	var cr := list[i]
	return {"on": cr["atk"] == &"throw", "x": float(cr.get("thx", INF)), "z": float(cr.get("thz", INF)), "at": float(cr["at"]),
		"ring": _th_rings.has(i) and (_th_rings[i] as MeshInstance3D).visible}

func ring_visible(i: int) -> bool:
	return _rings.has(i) and (_rings[i] as MeshInstance3D).visible

## T151: Ruinenwaechter: breite Gestalt aus bemoostem Stein (Mass vor G_SCALE), Kopf vorn (-Z), kalt leuchtende Augen.
static func _guard_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var stone := Color(0.46, 0.47, 0.43)
	var moss := Color(0.30, 0.38, 0.24)
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 1.0, 0), Vector3(0.9, 1.0, 0.55), stone)             # Rumpf
	for sx in [-1.0, 1.0]:   # T168: verwitterte Schulterplatten (je Seite schraeg, mit abgebrochener Ecke)
		CreatureSurface.part(verts, norms, cols, idx, Vector3(sx * 0.33, 1.56, 0.02), Vector3(0.55, 0.21, 0.62), moss, Basis(Vector3.BACK, -sx * 0.16))
		CreatureSurface.part(verts, norms, cols, idx, Vector3(sx * 0.55, 1.66, 0.20), Vector3(0.16, 0.09, 0.20), moss.darkened(0.25), Basis(Vector3.UP, sx * 0.4))
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 1.50, 0.02), Vector3(0.42, 0.13, 0.58), stone.darkened(0.05))   # Nacken zwischen den Platten
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 1.85, -0.05), Vector3(0.44, 0.4, 0.42), stone.darkened(0.1))   # Kopf
	for ax in [-0.68, 0.68]:
		CreatureSurface.part(verts, norms, cols, idx, Vector3(ax, 0.95, 0.0), Vector3(0.24, 1.0, 0.26), stone.darkened(0.06))   # Arme
		CreatureSurface.part(verts, norms, cols, idx, Vector3(ax, 0.38, -0.04), Vector3(0.32, 0.3, 0.34), moss.darkened(0.1))   # Faeuste
	for lx in [-0.22, 0.22]:
		CreatureSurface.part(verts, norms, cols, idx, Vector3(lx, 0.25, 0.0), Vector3(0.3, 0.5, 0.32), stone.darkened(0.15))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, _body_material(&"guard"))
	var ev := PackedVector3Array()
	var en := PackedVector3Array()
	var ec := PackedColorArray()
	var ei := PackedInt32Array()
	for ex in [-0.11, 0.11]:
		Ruins._add_rbox(ev, en, ec, ei, Vector3(ex, 1.9, -0.27), Vector3(0.09, 0.06, 0.04), Color(0.45, 0.95, 1.0))
	var arr2 := []
	arr2.resize(Mesh.ARRAY_MAX)
	arr2[Mesh.ARRAY_VERTEX] = ev
	arr2[Mesh.ARRAY_NORMAL] = en
	arr2[Mesh.ARRAY_COLOR] = ec
	arr2[Mesh.ARRAY_INDEX] = ei
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr2)
	m.surface_set_material(1, _eye_material())
	return m

## T150: Steinlaeufer: niedriger, langer Vierbeiner aus grauem Fels, Kopf vorn (-Z), gelbe Augen.
static func _runner_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var rock := Color(0.42, 0.41, 0.40)
	var dark := Color(0.28, 0.27, 0.27)
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 0.62, 0.05), Vector3(0.62, 0.55, 1.15), rock)
	for k in 3:   # T168: drei Rueckenplatten wie Schuppen (vorher eine)
		CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 0.95 + 0.015 * k, -0.18 + 0.30 * k), Vector3(0.44 - 0.04 * k, 0.15, 0.30), rock.lightened(0.12 + 0.04 * k), Basis(Vector3.RIGHT, -0.22))
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 0.72, -0.72), Vector3(0.38, 0.36, 0.42), rock.darkened(0.08))   # Kopf
	for lx in [-0.24, 0.24]:
		for lz in [-0.35, 0.45]:
			CreatureSurface.part(verts, norms, cols, idx, Vector3(lx, 0.17, lz), Vector3(0.16, 0.34, 0.16), dark)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, _body_material(&"runner"))
	var ev := PackedVector3Array()
	var en := PackedVector3Array()
	var ec := PackedColorArray()
	var ei := PackedInt32Array()
	for ex in [-0.1, 0.1]:
		Ruins._add_rbox(ev, en, ec, ei, Vector3(ex, 0.78, -0.94), Vector3(0.07, 0.06, 0.04), Color(1.0, 0.85, 0.2))
	var arr2 := []
	arr2.resize(Mesh.ARRAY_MAX)
	arr2[Mesh.ARRAY_VERTEX] = ev
	arr2[Mesh.ARRAY_NORMAL] = en
	arr2[Mesh.ARRAY_COLOR] = ec
	arr2[Mesh.ARRAY_INDEX] = ei
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr2)
	m.surface_set_material(1, _eye_material())
	return m

static func _mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var skin := Color(0.06, 0.06, 0.09)
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 0.95, 0), Vector3(0.7, 1.1, 0.45), skin)
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 1.72, -0.05), Vector3(0.42, 0.42, 0.42), skin.lightened(0.05))
	CreatureSurface.part(verts, norms, cols, idx, Vector3(-0.47, 0.85, 0.0), Vector3(0.16, 1.0, 0.16), skin)
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0.47, 0.85, 0.0), Vector3(0.16, 1.0, 0.16), skin)
	for lx in [-0.18, 0.18]:
		CreatureSurface.part(verts, norms, cols, idx, Vector3(lx, 0.2, 0.0), Vector3(0.22, 0.4, 0.25), skin)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, _body_material(&"base"))
	# Augen: leuchtend, unbeleuchtet (zweite Flaeche)
	var ev := PackedVector3Array()
	var en := PackedVector3Array()
	var ec := PackedColorArray()
	var ei := PackedInt32Array()
	for ex in [-0.1, 0.1]:
		Ruins._add_rbox(ev, en, ec, ei, Vector3(ex, 1.76, -0.27), Vector3(0.08, 0.06, 0.04), Color(1.0, 0.6, 0.15))
	var arr2 := []
	arr2.resize(Mesh.ARRAY_MAX)
	arr2[Mesh.ARRAY_VERTEX] = ev
	arr2[Mesh.ARRAY_NORMAL] = en
	arr2[Mesh.ARRAY_COLOR] = ec
	arr2[Mesh.ARRAY_INDEX] = ei
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr2)
	m.surface_set_material(1, _eye_material())
	return m

## Koerper: Vertexfarbe, bei einem Treffer (INSTANCE_CUSTOM.x = Aufhellung 0..1) hell und leuchtend.
## T174: Shader einmal je Programmlauf (statisch): ein neuer Shader je Kreaturen-Knoten (Segmentwechsel) wird vom Treiber jedes Mal neu uebersetzt.
static var _body_sh: Shader
static var _eye_sh: Shader
static var _bar_sh: Shader

## T342: Material einer Art: der gemeinsame Koerper-Shader mit dem Versatz der Art und dem gemeinsamen Rauschbild.
static func _body_material(kind: StringName) -> ShaderMaterial:
	CreatureSurface.sync()
	var m := CreatureSurface.material(_body_shader(), kind)
	if kind == &"ember" or kind == &"ember_hot":
		m.set_shader_parameter("self_glow", 1.15 if kind == &"ember_hot" else 0.85)   # T334
	return m

static func _body_shader() -> Shader:
	if _body_sh != null:
		return _body_sh
	var sh := Shader.new()
	CreatureSurface.ensure_globals()
	sh.code = "shader_type spatial;\n" + CreatureSurface.GLSL + """
varying float flash;
varying float vari;
varying float isle;
varying vec3 lp;
uniform float self_glow = 0.0;   // T334: Eigenleuchten (nur der Glutgeist)
%s
void vertex() { flash = INSTANCE_CUSTOM.x; vari = INSTANCE_CUSTOM.y; isle = INSTANCE_CUSTOM.z; lp = VERTEX; CS_VERTEX }   // T350-Nebenbefund: isle, lp und die Farbtabellen (T306) gingen im Merge mit T342 verloren
void fragment() {
	vec3 c = COLOR.rgb;
	int k = int(round(isle * 8.0));   // T306: Inseltyp (IslandEnemies.ORDER); 0 Heimat = unveraendert
	if (k > 0) { c = mix(c, ISLE_BODY[k], %s); }
	int v = int(round(vari * 3.0));   // T154: 0 A blass/gruenlich, 1 B normal, 2 C dunkel/rot, 3 D fast schwarz
	if (v == 0) { c = mix(c, vec3(0.62, 0.74, 0.52), 0.55); }
	else if (v == 2) { c = mix(c, vec3(0.42, 0.06, 0.05), 0.6); }
	else if (v == 3) { c = mix(c, vec3(0.02, 0.02, 0.025), 0.85); }
	c = cs_apply(c, COLOR.a);   // T342: Oberflaeche + Dunkelrand (Staerke 0 ausserhalb der Formstufe 1)
	ALBEDO = mix(c, vec3(0.9, 0.75, 0.65), flash * 0.85);
	EMISSION = vec3(1.0, 0.7, 0.55) * flash * 0.7 + c * self_glow;
	if (self_glow > 0.0) { ALBEDO *= 0.2; }   // sonst faerbt das blaue Himmelslicht die Flamme grau
	if (k == %d) {   // T306: Vulkan glimmt - Russschwarz mit gluehenden Rissen (Muster im Koerper fest, wandert nicht mit der Welt)
		float crack = smoothstep(0.78, 0.92, 0.5 + 0.5 * sin(lp.x * 17.0 + lp.y * 23.0) * sin(lp.z * 19.0 - lp.y * 13.0 + 1.3));
		EMISSION += ISLE_ACC[k] * (%s + %s * crack);
	}
	ROUGHNESS = 1.0;
}
"""
	sh.code = sh.code % [_isle_consts(), IslandEnemies.BODY_MIX, IslandEnemies.index(&"vulkan"), IslandEnemies.GLOW, IslandEnemies.CRACK_GAIN]
	_body_sh = sh
	return sh

## T306: Farbtabellen der Inseltypen als Shader-Konstanten (aus IslandEnemies.COLORS; Heimat: Platzhalter, wird nicht gemischt).
static func _isle_consts() -> String:
	var body := []
	var acc := []
	for t: StringName in IslandEnemies.ORDER:
		var pair: Array = IslandEnemies.COLORS.get(t, [Color.BLACK, Color.BLACK])
		body.append("vec3(%.3f, %.3f, %.3f)" % [pair[0].r, pair[0].g, pair[0].b])
		acc.append("vec3(%.3f, %.3f, %.3f)" % [pair[1].r, pair[1].g, pair[1].b])
	var n := IslandEnemies.ORDER.size()
	return "const vec3 ISLE_BODY[%d] = vec3[%d](%s);\nconst vec3 ISLE_ACC[%d] = vec3[%d](%s);" % [n, n, ", ".join(body), n, n, ", ".join(acc)]

## T154: Augen unbeleuchtet in Vertexfarbe; Variante D: gluehend rot und heller als alles andere.
static func _eye_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	if _eye_sh != null:
		m.shader = _eye_sh
		return m
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded;
varying float vari;
varying float isle;
%s
void vertex() { vari = INSTANCE_CUSTOM.y; isle = INSTANCE_CUSTOM.z; }
void fragment() {
	vec3 c = COLOR.rgb;
	int k = int(round(isle * 8.0));   // T306: Augen im Akzent des Inseltyps
	if (k > 0) { c = ISLE_ACC[k] * 1.3; }
	if (int(round(vari * 3.0)) == 3) { c = vec3(1.0, 0.18, 0.08) * 1.6; }
	ALBEDO = c;
}
""" % _isle_consts()
	_eye_sh = sh
	m.shader = sh
	return m

## Lebensanzeige: Quad, das zur Kamera zeigt; links rot bis `frac`, rechts dunkel, Teilstriche je `segs`.
static func _bar_shader() -> Shader:
	if _bar_sh != null:
		return _bar_sh
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float frac = 1.0;
uniform float segs = 3.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float edge = (UV.y < 0.14 || UV.y > 0.86 || UV.x < 0.02 || UV.x > 0.98) ? 1.0 : 0.0;
	float gap = fract(UV.x * segs);
	float tick = (gap < 0.03 || gap > 0.97) ? 1.0 : 0.0;
	vec3 col = UV.x <= frac ? vec3(0.9, 0.12, 0.1) : vec3(0.18, 0.04, 0.04);
	col = mix(col, vec3(0.02), max(edge, tick));
	ALBEDO = col;
}
"""
	_bar_sh = sh
	return sh

## Lichtquellen aus Spieler (Fackel in der Hand) und gebauten Lampen: [{pos, r}].
static func light_sources(hand: HandTool, ppos: Vector3, bld: Builder) -> Array:
	var out := []
	if hand != null and hand.light_energy() > 0.05:
		out.append({"pos": ppos, "r": LIGHT_R})
	if bld != null:
		for p in bld.pieces:
			var r := Recipes.find(p["id"])
			if r.has("light") and bld.light_energy(p["uid"]) > 0.05:
				out.append({"pos": p["pos"], "r": minf(LIGHT_R, float(r["light"]["range"]) * 0.6)})
	return out

func _process(delta: float) -> void:
	if vitals != null:
		vitals.advance(delta)
	var pp := player.global_position if player != null else Vector3(INF, 0, INF)
	advance(delta, pp, light_sources(hand, pp, builder) if player != null else [])
