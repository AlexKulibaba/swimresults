# Swimcloud's legal ground for publishing swimmers' results, and whether it applies to us

> Research notes, not legal advice. Compiled 2026-11-22 for the "history across meets" discussion (see ADR 0001 and ADR 0002).

**How to read this.** Each claim carries a reference number. **Source:** marks what a primary source says (quoted or closely paraphrased). **Inference:** marks my own reasoning from those sources. Confidence is given as high, medium or low.

**Access caveat for Swimcloud.** `swimcloud.com` and `support.swimcloud.com` answer automated requests with HTTP 403 (a Cloudflare challenge), and the Wayback Machine was not reachable from this environment. I read Swimcloud's own pages only as **search-engine extracts of those exact URLs**. References marked *(extract)* are those pages. Treat them as medium confidence: the wording is the company's, but I could not see the whole page, its date or its context. Something missing from an extract does not prove it is missing from the page.

---

## 1. Short answer

Swimcloud builds a profile for every swimmer named in a complete meet result file that meet hosts, coaches or associations send it (Hy-Tek even has a built-in upload), and treats official results as permanent. Its ground is American: COPPA only covers data collected *from* children under 13, state privacy laws exclude "publicly available" information, and US courts treat republishing public sports facts as free speech nobody owns. None of that carries over. Under the GDPR every publication needs its own Art. 6 basis, the balancing weighs children heavily, public-source data still needs Art. 14 notices, and anyone can object under Art. 21. German regulators and the DSV treat online results as a short-lived, data-minimised exception.

- **Tier 1 (private, on the device):** covered. The user is within the household exemption, and as long as nothing reaches us, we process nothing.
- **Tier 2 (club sharing):** outside the household exemption. It works with the club as controller, inside the club, with minimised data and a way to object.
- **Tier 3 (public, Swimcloud-like):** not defensible for us on our own, especially for minors. It would need the DSV (or its regional federations) as controller or partner, and even then only in a form much narrower than Swimcloud's.

---

## 2. Swimcloud: its sources and its stated basis

### 2.1 Who runs it

- **Source:** The privacy policy names "CollegeSwimming.com, LLC" as the "data controller" for data collected when you visit the website. It says the policy and "our legal obligations hereunder are subject to the laws of the State of Colorado regardless of your location" [1]. The terms page is titled "CollegeSwimming.com Terms & Conditions" [2]. (extract)

### 2.2 Where the results come from

- **Source:** "Swimcloud creates swimmer profiles from meet result files that get submitted to us by coaches, meet administrators, and swimming organizations all across the world." Swimmers can then claim their profile for free [5]. (extract)
- **Source:** Results arrive in one of three ways. Meets run on Swimcloud's own Meet Manager publish automatically. Otherwise the meet administrator uploads the file on the meet's Files tab, or anyone emails it to `results@swimcloud.com`. Swimcloud requires one complete file with every team; single-team or partial files are rejected [3]. (extract)
- **Source:** Accepted formats include Hy-Tek `.cl2`/`.sd3`, TeamUnify `.sd3`, SwimTopia `.hy3`/`.sd3` and Lenex. PDFs and screenshots are not accepted [3]. (extract)
- **Source (vendor integration):** The Hy-Tek Meet Manager user guide has an "Export Results to Swimcloud" function. Swimcloud's site is "designed to receive HY-TEK's results directly from MEET MANAGER using MM's built in FTP engine". The page says nothing about permissions, terms or privacy [12]. (fetched directly)
- **Source:** Swimcloud does not sync with USA Swimming's SWIMS database, so a meet that appears in SWIMS does not automatically appear on Swimcloud [4]. (extract)
- **Source (partnerships):** Swimcloud has an association partner program; partner pages exist for high-school leagues and state associations. One such page claims coverage of "high school swimming in every state and club swimming in every LSC" whether or not the league is a partner [10]. A help article says that beginning in 2025, Regional Administrators are appointed only where "a formal partnership agreement has been established" [8]. For the New York State Public High School Athletic Association, Swimcloud says an audit confirmed that it "only gathers directory information as defined by the Family Education Rights and Privacy Act": name, gender, athletic participation (competition results) and grade level [9]. (all extract)
- **Not found:** any licence from USA Swimming or the NCAA, or any statement that Swimcloud scrapes public results pages. Its help pages describe submission only [3][4]. I cannot rule out other channels. (Confidence: medium that submission plus Hy-Tek upload plus association partnerships are the main channels.)

### 2.3 People who never signed up, removal, and minors

- **Source:** The privacy policy describes using a child's information to "match and merge their registration with existing swimmers' profiles" [1]. This confirms that profiles exist before anyone registers. (extract)
- **Source:** "Official meet results are permanent records and cannot be removed" [6]. Coaches can "invalidate" a time, which removes it from profiles, top-times lists and rankings but "does not delete the time from the meet results" [7]. (extract)
- **Source:** The deletion right in the policy is framed in CCPA terms and excludes public information: "We cannot delete publicly available information, including but not limited to public records, information that we have a reasonable basis to believe is lawfully made available to the general public by the consumer or from widely distributed media" [1]. (extract)
- **Source (COPPA):** The policy has a COPPA section about *registered users under 13*. A child must give name, birth date, gender, team, country and, if requested, a parent's email. Parents can review, correct or delete the child's information [1]. (extract)
- **Source (the law):** Under the COPPA Rule, "Collects or collection means the gathering of any personal information *from a child*" by online means, and "Child means an individual under the age of 13" [13].
- **Inference:** Results about a child that a meet host submits are not collected *from* the child, so COPPA does not reach Swimcloud's core activity. It only applies when the child registers. (High confidence.)

### 2.4 What Swimcloud says about the GDPR and Europe

- **Source:** The policy has a GDPR section. It names CollegeSwimming.com, LLC as controller, lists EEA rights including "the right to object to our processing of your personal information" and portability, promises an answer within one month, and points to a "Data Protection Officer". It also says that using the website counts as consent to exporting personal data to the United States [1]. (extract)
- **Not found in the extracts:** any Art. 6 legal basis for athletes who never signed up, any EU representative under Art. 27, any Art. 14 notice to people whose data came from meet files, and any GDPR-specific treatment of minors. (Confidence: medium-low that these are really absent, given the access caveat.)
- **Source (coverage):** Swimcloud has a Germany country page with national top-swimmer rankings by season, a team page for the German Swimming Federation, and result pages for European meets such as a Luxembourg meet and a London meet [11]. (extract; search listings only)
- **Not verified:** whether Swimcloud holds results of German *domestic* age-group meets, and who submitted the European meet files.

### 2.5 Controversy, regulators and courts

- I found no FTC, state attorney-general, EU regulator or court action against Swimcloud, and no reported dispute about Swimcloud and minors. These searches were general web searches; absence of results is weak evidence.
- The closest EU case law on publishing athletes' data is the doping-sanction line (section 3.4).

---

## 3. Why that ground does or doesn't transfer to the EU and Germany

### 3.1 What Swimcloud's ground really is (US)

- **No privacy obstacle.** There is no general federal privacy law. COPPA does not cover results submitted by third parties (2.3). The state-law "publicly available" carve-out is the one Swimcloud's own policy relies on [1][13].
- **Publishing is protected speech.**
  - **Source:** "the creation and dissemination of information are speech for First Amendment purposes" [14].
  - **Source:** In a case about fantasy sports, the Eighth Circuit held that players' names and statistics are "all readily available in the public domain, and it would be strange law that a person would not have a first amendment right to use information that is available to everyone". The court held that the First Amendment rights "supersede the players' rights of publicity" [15].
- **Nobody owns the facts.** **Source:** "Facts, whether alone or as part of a compilation, are not original and therefore may not be copyrighted." The Supreme Court rejected "sweat of the brow" protection for compilations [16].
- **Inference:** Swimcloud's model works because US law starts from "public facts may be republished". Its privacy policy does not need to justify publication; it only manages registered accounts. (High confidence.)

### 3.2 The GDPR starts from the opposite end

- **Scope (Art. 3).** **Source:** The GDPR applies to processing "in the context of the activities of an establishment of a controller or a processor in the Union" [18].
  - **Inference:** We are in Germany, so the GDPR applies to us in full, whatever Swimcloud gets away with. For Swimcloud itself, Art. 3(2) (offering services to people in the Union, or monitoring their behaviour) probably applies, and its own policy acknowledges the GDPR [1][18]. Art. 27 would then require an EU representative unless processing is "occasional" and "unlikely to result in a risk" [18]. I did not find one. (Medium confidence.)
- **Public availability is not a legal basis.** Each processing needs one of the Art. 6(1) grounds. For a private operator publishing other people's results, only (a) consent or (f) legitimate interests are realistic [19].
  - **Source:** Art. 14 explicitly covers data "not obtained from the data subject" and requires telling people "from which source the personal data originate, and if applicable, whether it came from publicly accessible sources" [20].
  - **Inference:** The GDPR assumes public-source data is still regulated. (High confidence.)
- **Children weigh heavily.** **Source:** Art. 6(1)(f) applies "except where such interests are overridden by the interests or fundamental rights and freedoms of the data subject … in particular where the data subject is a child" [19]. Recital 38: "Children merit specific protection with regard to their personal data" [19].
- **Reasonable expectations.** **Source:** Recital 47 asks whether the data subject "can reasonably expect at the time and in the context of the collection of the personal data that processing for that purpose may take place" [19].
- **Right to object.** **Source:** Under Art. 21(1), a person may object "at any time" to processing based on Art. 6(1)(f). The controller must stop "unless the controller demonstrates compelling legitimate grounds" that override the person's interests [21]. Under Art. 21(4), the right must be brought to their attention "at the latest at the time of the first communication" [21]. Art. 17(1)(c) then gives a right to erasure [21].
  - **Inference:** Swimcloud's "official results are permanent" stance [6] would not survive Art. 21/17 in the EU unless overriding grounds are shown for each person. (Medium-high confidence.)
- **Information duty (Art. 14).** **Source:** The controller must inform each person "within a reasonable period … but at the latest within one month" (Art. 14(3)(a)), including the legitimate interest pursued and the source [20]. There is an exception where informing would be impossible or need "a disproportionate effort", but then the controller "shall take appropriate measures … including making the information publicly available" (Art. 14(5)(b)) [20].

### 3.3 Freedom of expression does not rescue a results database

- **Source:** Art. 85 leaves it to Member States to reconcile data protection with free expression, "including processing for journalistic purposes" [23].
- **Source (Germany):** The media privilege in the Medienstaatsvertrag (§ 23 MStV) covers broadcasters and press undertakings when they process data "zu journalistischen Zwecken" (for journalistic purposes) [36].
- **Source (BGH, rating portal):** In the *spickmich* case, the court held that the mere transmission of collected data to users does not fall under press protection. Automatic listing is not yet journalistic-editorial design; that requires that "die meinungsbildende Wirkung für die Allgemeinheit prägender Bestandteil des Angebots" (the opinion-forming effect for the general public is a defining part of the offering) (Rn. 31–32). The court also counted it in the portal's favour that data could not be retrieved through a search engine and that users had to register (Rn. 48, 58) [35].
- **Source (ECtHR Grand Chamber, Finnish tax data):** The court found no Art. 10 violation when Finland stopped a publisher from republishing raw tax data en masse. Public access to the data "did not necessarily or automatically mean that there was also a public interest in disseminating en masse such raw data in unaltered form without any analytical input" (§ 175). "The fact that the data in question were accessible to the public under the domestic law did not necessarily mean that they could be published to an unlimited extent" (§ 190) [30].
- **Inference:** A searchable profile and ranking database built automatically from meet files would very likely not qualify as journalism in Germany. It would need an ordinary Art. 6 basis. (Medium-high confidence; spickmich predates the GDPR.)

### 3.4 CJEU case law

- **C-621/22 *KNLTB* (4 Oct 2024)** [24]. Facts: the Dutch tennis federation sold members' data to sponsors; the regulator fined it EUR 525,000.
  - **Source:** A purely commercial interest can be a legitimate interest, and it need not be laid down in law, but it must be lawful (paras 40, 48–49, operative part). The three conditions are cumulative (para 37). Processing must be "strictly necessary" (operative part) and must not be achievable "just as effectively by other means less restrictive" of fundamental rights (para 42). Members' reasonable expectations carry "particular importance" (para 55). A less intrusive option was to inform members beforehand and ask them (paras 51–52).
  - **Inference:** A commercial or hobby interest in rankings can qualify. But a sports federation's own members have expectations formed by the federation's notices, and a third party is judged against those expectations and against the less intrusive means the federation already uses. (Medium-high confidence.)
- **C-439/19 *Latvijas Republikas Saeima* (22 June 2021, Grand Chamber)** [25]. Facts: a public register of traffic penalty points was open to anyone and passed to commercial re-users.
  - **Source:** Public access "is liable to stigmatise the data subject" (para 75). Necessity requires checking whether the aim can be met "by other means less restrictive" (para 110). The GDPR precluded both general public access "without the person requesting access having to establish a specific interest" and disclosure "to economic operators for re-use" (operative points 2–3). Data protection for re-used public-sector data "must, in any event, be determined on the basis of the GDPR" (para 128).
  - **Inference:** The case concerned offence data (Art. 10) and a public body (Art. 6(1)(e)), so it is a stricter setting than swim times. Its logic still applies by analogy: making data available to everyone, plus commercial re-use, is a serious interference that must beat less intrusive options. (Medium confidence on transfer.)
- **C-474/24 *NADA Austria* (14 July 2026)** [29]. I read the press release only, not the judgment.
  - **Source:** Publishing the names of *professional* athletes who broke anti-doping rules may be compatible with the GDPR. But "the entity responsible for the publication must be able, prior to the publication, to carry out an individual balancing exercise", and the publication "must observe the principle of proportionality, in particular as regards the length of the publication period."
  - **Inference:** If a time limit and an individual balancing test are needed for naming adult professionals for doping violations, which serves a recognised public interest, then permanent public profiles of child amateurs face a higher bar. (Medium confidence.)
- **Household exemption: Ryneš C-212/13, Lindqvist C-101/01, Jehovan todistajat C-25/17.** See tier 1 and tier 2 below [26][27][28].

### 3.5 German regulators

- **LfDI Baden-Württemberg, "Datenschutz im Verein nach der DS-GVO", Stand 24.06.2020, § 5.6** [32]. **Source** (German, with a gloss):
  - Publishing on the internet without a password is a transfer "an Jedermann" (to everyone). It is "grundsätzlich nicht unproblematisch" (problematic in principle) because of worldwide reach, because the medium "nichts mehr vergisst" (forgets nothing), because it is searchable, and because of possible "Profilbildung" (profiling).
  - Club publication on the internet is "grundsätzlich unzulässig" (in principle not allowed) without express consent. As an exception, results, rankings and the results of external participants "können ausnahmsweise auch ohne Einwilligung kurzzeitig ins Internet eingestellt werden" (may exceptionally be put online briefly without consent), if the people concerned are informed and no overriding interests prevail. The legal basis is Art. 6(1)(f).
  - How long is allowed depends on the event's importance. Ranking data "stammen jedoch aus allgemein zugänglichen Quellen" (come from generally accessible sources), but rankings are a compilation and evaluation of them.
  - At most surname, first name, club and, "eventuell in begründeten Ausnahmefällen" (possibly in justified exceptional cases), the birth year may be shown. A full birth date, photo or address needs express consent. Data must be deleted after a reasonable time.
  - § 5.7 suggests password-protected intranet areas as the alternative. § 5.4: umbrella federations count as third parties relative to a club's members. § 1.3.4: children under 13 can generally not oversee the consequences of consenting.
- **HBDI Hessen, "Datenschutz im Verein", Stand 13.06.2018** [33]. Hessen's regulator is the DSV's competent authority [39].
  - **Source:** "Ergebnisse von öffentlichen Wettkämpfen dürfen in der Regel auch ohne die ausdrückliche Zustimmung der Teilnehmer veröffentlicht werden" (results of public competitions may as a rule be published without the participants' express consent). If a participant explains a special interest in protection against publishing "Name und Vereinszugehörigkeit" (name and club), "Dem sollte dann gefolgt werden" (that should then be followed).
- **DSK / BfDI:** I found no specific guidance on sports results.
- **Inference:** German regulators accept publication of results *of a meet*, by the clubs and federations running sport, with name and club, briefly, with an opt-out. That is far from a permanent, nationwide, searchable profile per child. (High confidence that this is their direction; the BW text is from 2020 and I found no newer version.)

### 3.6 What the DSV itself says (the source of our data)

- **WB-AT, Fassung 30.11.2024** [37].
  - **Source:** The registration form (§ 21(4)(i)) contains a declaration by the athlete, where required their legal guardian, and the club, that "die Wettkampfdaten (Name, Vorname, Geburtsjahr, Geschlecht, Vereinsname, ID, Wettkampfergebnisse)" (competition data: name, first name, birth year, gender, club, ID, results) may go into entry lists, protocols, match reports and best lists and may be published "auch auf elektronischem Weg z. B. über das Internet" (also electronically, e.g. on the internet).
  - **Source:** Data visible in the licence register or portal may be used only for the user's own tasks; "Vervielfältigungen und Veröffentlichungen dieser Daten sind untersagt" (copying and publishing these data is prohibited) (§ 5(3)(d)). This covers register data, not results.
- **WB-FT Schwimmen, Fassung 12.03.2023** [38]. I could not load the 2024 version.
  - **Source:** The protocol and results file contain each swimmer's "Personen-ID, Namen, Vornamen, Geburtsjahrgang", club, club ID and time (§ 135(3)). The internet results service and publishing the protocol and the results file in DSV format do not need the referee's sign-off (§ 135(10)).
  - **Source:** The DSV itself publishes annual best lists, including "die Bestenliste für die Geburtsjahrgänge der 12- bis 19-jährigen Sportler" (best lists by birth year for 12- to 19-year-olds), compiled only from protocols in the DSV standard format (§ 141).
- **DSV privacy notice "Teilnahme an Wettkampfveranstaltungen", Juni 2025** [39].
  - **Source:** Running a competition is based on Art. 6(1)(b). Record and best lists are based on Art. 6(1)(f). Start lists and results are published "mittels Live-Timing und Protokolldateien auf der Veranstaltungshomepage, der Verbandshomepage sowie im DSV-Portal" (via live timing and protocol files on the event site, the federation site and the DSV portal), also under Art. 6(1)(f). Archiving for research and archive purposes is permanent.
  - **Source:** Named recipients are the organiser, the host, the DSV licence office, the clubs and IT processors. Photos and videos of children need a guardian's consent. The objection channel is `datenschutz@dsv.de`.
- **DSV privacy notice "Lizenzwesen" (header INF_13_Lizenz 9/2022; the current file was created in August 2025)** [40].
  - **Source:** Publication is based on Art. 6(1)(f). The interests named are promoting swimming, public relations, talent identification and "Leistungsvergleiche zwischen Schwimmer/-innen" (performance comparisons between swimmers).
  - **Source:** The DSV says its balancing came out in its favour partly because of "der zeitlich beschränkten Veröffentlichung von Daten" (the time-limited publication of data) and access restrictions.
  - **Source:** Results, protocols and entry lists are online only for "das aktuelle und das abgelaufene Kalenderjahr" (the current and the previous calendar year). Best and record lists have no time limit.
  - **Source:** On request, an athlete goes on a "Datenschutzliste" (privacy list), so that publication, and partly passing on of protocols and best lists, stops.
  - **Source:** Recipients are clubs, regional federations, coaches, the public via the DSV website and social media, and "ggf. Nationale und internationale Dachorganisationen" (where applicable, national and international umbrella bodies). Third-party aggregators or apps are not mentioned.
- **Inference:** The DSV's own balancing test depends on limits (two calendar years online, DSV-controlled channels, a privacy list) that a third-party permanent profile site would remove. Athletes' reasonable expectations (Recital 47, KNLTB para 55) are shaped by these notices. A third party republishing the data is a new controller and needs its own basis; it cannot borrow the DSV's. (Medium-high confidence.)

### 3.7 Two European analogues

- **swimrankings.net** (closest to Swimcloud). The site returned HTTP 403, and its privacy policy could not be read.
  - **Source:** Its terms say "The displayed results and data about athletes is based on information provided by the meet organizers" and "All data is owned by meet host and the participating federations" [41]. (extract)
  - **Source:** Its FAQ (last edited 2016) says "The national federations are responsable to send us the results of meets in their country" and "detailed rankings are only available for federations, who entered an agreement with us" [42].
  - **Inference:** swimrankings works through federation agreements, not through a claim that public data is free to use. **Not verified:** whether the DSV has such an agreement, or on what GDPR basis.
- **fussball.de (DFB), the German player-profile site** [34].
  - **Source:** Publication is based on Art. 6(1)(f), with the interest of informing the public about football.
  - **Source:** In the section on public relations and FUSSBALL.DE, right after the description of publishing players' names and match-report data: "Bei Kindern und Jugendlichen unter 16 Jahren erfolgt eine Veröffentlichung … nur aufgrund einer gesonderten Einwilligung der gesetzlichen Vertreter" (for under-16s, publication only with separate consent of the legal guardians).
  - **Source:** Players can decide whether their name appears. "Spieler*innenprofile werden nicht von Suchmaschinen durchsucht" (player profiles are not indexed by search engines). Objection goes via the club, DFBnet or the DFB company.
  - **Inference:** Germany's largest federation runs a profile site under legitimate interest only with consent for under-16s, a name opt-out and no search-engine indexing. That is a realistic ceiling for tier 3 in Germany. (Medium-high confidence.)

### 3.8 Database right (matters for tier 3 regardless of the GDPR)

- **Source:** The maker of a database showing "substantial investment in either the obtaining, verification or presentation of the contents" has a right to prevent extraction or re-use of a substantial part. Repeated and systematic extraction of insubstantial parts is also caught when it conflicts with normal exploitation (Art. 7(1), 7(5) Directive 96/9/EC [43]; § 87a(1), § 87b(1) UrhG [44]).
- **Source:** Investment in "obtaining" means resources used "to seek out existing independent materials and collect them", not resources used to *create* the data (C-203/02 *BHB*, paras 31–34 [45]). Resources used to set the dates, times and pairings of football fixtures do not count (C-444/02 *Fixtures Marketing v OPAP*, operative part [46]).
- **Source:** An aggregator that copies and indexes a freely accessible database "extracts" and "re-utilises" it. The maker can prohibit this where it risks the maker's ability to redeem the investment, after striking "a fair balance" with users' and competitors' interests (C-762/19 *CV-Online*, paras 37, 41–47 [47]).
- **Inference (medium confidence):**
  - A single meet's protocol is mostly *created* by running and timing the meet, so a meet organiser's own sui generis claim over one file is weak (BHB/OPAP).
  - The DSV's national result and best-list collection is different. Protocols are gathered from every organiser (§ 18 WB-AT, § 141(5) WB-FT SW) and checked against the licence register, which is investment in obtaining and verifying [37][38]. That is a plausible protected database, and swimrankings' terms assert that federations own the data [41].
  - A tier-3 site that systematically ingests every meet file, or reuses DSV best lists, could amount to repeated, systematic extraction that rebuilds the DSV's database.
  - This is one more reason tier 3 needs the DSV's agreement.

---

## 4. Per-tier assessment

### Tier 1: private history on the device

- **The user.**
  - **Source:** The GDPR does not apply to processing "by a natural person in the course of a purely personal or household activity" (Art. 2(2)(c)), meaning activity "with no connection to a professional or commercial activity" (Recital 18) [17]. The exemption "must be narrowly construed", and "purely" means "not simply a personal or household activity" (Ryneš, paras 29–30) [26]. It does not cover activity whose purpose is to make data "accessible to an unrestricted number of people" or that is "directed outwards from the private setting" (C-25/17, paras 42, 44) [28].
  - **Inference:** A parent, swimmer or fan who collects meet files and views personal bests, progression and head-to-head comparisons on their own device fits the exemption. That is true even though the swimmers involved include other people's children. (High confidence.)
  - The exemption ends where use is tied to a role (a coach analysing for the club) or where output is shared beyond family and friends; that becomes tier 2.
- **Us, the app provider.**
  - **Source:** Recital 18 says the GDPR "applies to controllers or processors which provide the means for processing personal data for such personal or household activities" [17]. The EDPB says a controller need not have access to the data, and that lack of access does not rule out joint controllership (Guidelines 07/2020, paras 45, 56) [31].
  - **Inference:** If no meet data, history or usage data reaches anything we run, and we pursue no purpose of our own with the user's data, we do not process personal data and are neither controller nor processor. That is the condition ADR 0001 already sets. The risk rises with any server-side feature: sync, backups, telemetry, crash reports with content, or a "suggested swimmers" service. (Medium-high confidence.)
- **What's required:** Nothing GDPR-specific for us, as long as these hold:
  1. History stays on the device only.
  2. There is no upload, sync or analytics carrying content.
  3. There is an easy "delete all history" action.
  4. There is no one-click public sharing of the history (that would push the user out of the household exemption).
- **Verdict:** Covered by the household exemption for the user. We remain outside the GDPR as long as nothing reaches us.

### Tier 2: club sharing (the coach shares a file bundle)

- **Household exemption: no.**
  - **Inference from [27][28][26]:** Sharing with a club's swimmers and parents is directed outside the private setting and is done in the coach's club role, so it is not "purely" personal.
  - **Source:** The LfDI BW attributes to the club its officers ("Funktionsträger") and the people working for it, "soweit diese im Rahmen der Aufgabenerfüllung für den Verein tätig werden" (insofar as they act in carrying out the club's tasks) [32]. **Inference:** A coach sharing club history acts for the club, so the club is the controller. (High confidence.)
  - Edge case: a parent sharing with two or three related families stays closer to household use; this is not settled.
- **Legal basis.**
  - **Source:** For the club's *own members*, the LfDI BW accepts disclosure inside the club where it is "für die Erreichung des Vereinszwecks unbedingt erforderlich" (strictly necessary for the club's purpose), "was etwa bei Mannschaftsaufstellungen oder Spielergebnissen angenommen werden kann" (which can be assumed for line-ups or match results), under Art. 6(1)(b)/(f). This is in § 5.3, on notices and club publications [32].
  - **Source:** The LfDI BW puts results of "externe Teilnehmer" (external participants) under Art. 6(1)(f), and names a password-protected intranet as the alternative to public posting (§§ 5.6, 5.7) [32]. **Inference:** Other clubs' swimmers in the bundle (head-to-head) therefore rest on Art. 6(1)(f).
  - **Inference:** A closed club bundle is closer to "intranet" than "internet". (Medium confidence.)
- **What's required:**
  1. The club as controller: the bundle is listed in the club's record of processing (Art. 30) and mentioned in the club's privacy notice (Art. 13 for members). For other clubs' swimmers, rely on Art. 14(5)(b) and put the information on the club's website [20][32].
  2. Data minimisation in the bundle format. Name, birth year, club and times only. Drop full birth dates and DSV licence numbers by default: the LfDI BW requires consent for a full birth date [32], and an ID is not needed for viewing. Consider leaving out swimmers from other clubs, or limiting them to meets the club attended.
  3. An objection process (Art. 21): the coach removes a named swimmer on request, and the app supports excluding swimmers from bundles. Honour the DSV "Datenschutzliste" if the club learns of it [40].
  4. Not publicly posted: no public link and no upload to an open website. Be aware that parents can forward a file, which argues for minimal content.
  5. Retention: bundles that cover a season, not lifetime histories, or a documented reason for longer.
- **For us:** Still no server, so still not a controller under the tier 1 reasoning. The app's export defaults (what goes into a bundle) are where we can make the club's compliance easy.
- **Verdict:** Feasible, but as the club's processing (club as controller, Art. 6(1)(b)/(f)), kept inside the club, minimised, with a way to object. Not covered by the household exemption. (Medium confidence.)

### Tier 3: public Swimcloud-like site for Germany

- **Status:** We would be controller (Art. 3(1)) of a public, permanent, searchable database that profiles mostly minors. This is a transfer "an Jedermann" with the risks the LfDI BW lists (worldwide reach, permanence, searchability, profiling) [32]. It is clearly outside the household exemption (Lindqvist para 47: internet publication "accessible to an indefinite number of people") [27].
- **Legal basis:** only Art. 6(1)(f) is realistic. **Inference** on the three KNLTB conditions [24]:
  1. **Legitimate interest:** yes. Rankings and progression are a lawful interest, even a commercial one.
  2. **Strict necessity:** doubtful. The DSV already publishes national and birth-year best lists (§ 141 WB-FT SW) [38], and meet sites publish results for two calendar years [40]. Permanent per-swimmer profiles go beyond what is needed for that interest.
  3. **Balancing:** likely fails for minors. Art. 6(1)(f) names children expressly [19]. The athletes' reasonable expectations come from DSV notices promising time-limited publication on DSV-controlled channels and a privacy list [39][40]. German regulators allow results briefly, with name and club [32][33]. Even naming adult professionals for doping needs individual balancing and a time limit (C-474/24) [29]. General public access plus re-use was struck down in C-439/19 where less intrusive means existed [25]. The DFB's own practice is consent for under-16s [34].
  - (Confidence that an independent private tier 3 fails for minors: medium-high. For adults it is less clear, but it would still need limits.)
- **Other requirements, even with a basis:**
  - Art. 14 notices within one month to every swimmer. In practice that means Art. 14(5)(b) plus a public notice, which is weak for children [20].
  - A working Art. 21 objection and Art. 17 erasure process, synced with the DSV privacy list [21][40].
  - A data protection impact assessment under Art. 35(1), likely advisable given scale and children [22]. The Art. 35(3) examples do not clearly apply; this is my inference.
  - The database-right exposure toward the DSV (3.8).
  - No media privilege (3.3).
- **What would be required to make any version workable:**
  1. **A written agreement with the DSV (and/or the regional federations).** Ideally the DSV is controller and we are its processor (Art. 28), or joint controllers (Art. 26), so that publication sits inside the DSV's existing notices, purposes ("Leistungsvergleiche", talent identification) and objection channel [40]. This also settles the database right.
  2. **Fields limited** to name, birth year, club and results. No full birth date and no licence ID in public views [32].
  3. **Minors:** off by default or behind guardian consent (the DFB's under-16 model) [34]; at least no public individual profiles for minors.
  4. **No search-engine indexing** of person pages (the DFB practice and a spickmich factor) [34][35].
  5. **Retention aligned with the DSV:** results two calendar years, longer only for best and record lists [40].
  6. Art. 14 information through the registration form and DSV notices (the WB-AT § 21 declaration is the natural place [37]), plus a public privacy notice, an objection process and a DPIA.
- **Verdict:** Not feasible as an independent hobby project. Feasible only as a DSV-controlled or DSV-partnered service in a narrower form than Swimcloud: limited fields, protection for minors, no indexing, time limits.

---

## 5. Open questions

1. **Swimcloud's full privacy policy.** Does it name an Art. 6 basis for non-registered athletes, an Art. 27 EU representative, or an Art. 14 notice? I could only read search extracts [1]. Reading the page in a normal browser would settle this.
2. **German meets on Swimcloud.** Does Swimcloud hold German domestic age-group meets, and if so, who uploaded them? [11]
3. **DSV and swimrankings.** Is the DSV a swimrankings.net partner, what does that agreement say about re-use, and what does the swimrankings privacy policy say? Both were unreachable (403) [41][42].
4. **Current DSV rules.** Is there a 2024/2025 WB-FT Schwimmen that changes §§ 135/141? (The 2024 PDF URL returned 404.) What exactly is the "DSV-Portal" [39]?
5. **Licence IDs.** The DSV's registration declaration lists the ID as publishable [37], but the LfDI BW data list does not include it [32]. Should we strip it everywhere outside the app's local view?
6. **Terms of use for published LENEX files.** Do organisers publish them under any terms? ADR 0001 says no licence is given.
7. **Tier 2 edge.** Where exactly does a parent's small private group end and club processing begin?
8. **Unread texts.** The full C-474/24 judgment (I read only the press release) [29]. The EDPB Guidelines 1/2024 on legitimate interest (PDF text extraction failed). A 2018 Catalan regulator decision on publishing competition results that turned up in search but could not be loaded. These should be read before relying on this analysis for tier 3.
9. **Which German regulator** would be competent for us (depends on where the project is run from).

---

## 6. References

*(extract)* = read only through search-engine extracts of that URL, because the site blocks automated access.

1. Swimcloud, Privacy Policy. https://www.swimcloud.com/privacy/ (extract)
2. Swimcloud, "CollegeSwimming.com Terms & Conditions". https://www.swimcloud.com/terms/ (extract)
3. Swimcloud Help, "Submitting Meet Results to Swimcloud". https://support.swimcloud.com/hc/en-us/articles/7159725331347-Submitting-Meet-Results (extract)
4. Swimcloud Help, "Missing meet results and updating times". https://support.swimcloud.com/hc/en-us/articles/115007502607-Missing-meet-results-and-updating-times (extract)
5. Swimcloud Help, "Register for your Swimcloud swimmer profile". https://support.swimcloud.com/hc/en-us/articles/27070042882835-Register-for-your-Swimcloud-swimmer-profile (extract)
6. Swimcloud Help, "How are times updated?" / Managing Your Times FAQ. https://support.swimcloud.com/hc/en-us/articles/115007665388 (extract)
7. Swimcloud Help, "Invalidating Times". https://support.swimcloud.com/hc/en-us/articles/48582671146899-Invalidating-Times (extract)
8. Swimcloud Help, "Regional Administrators and Partnerships". https://support.swimcloud.com/hc/en-us/articles/4408989795603-Regional-Administrators-and-Partnerships (extract)
9. Swimcloud Help, "New York 2D Data Privacy Agreement". https://support.swimcloud.com/hc/en-us/articles/24029597448211-New-York-2D-Data-Privacy-Agreement (extract)
10. Swimcloud, partner page example (Knoxville Interscholastic Swim League). https://www.swimcloud.com/country/usa/prep/state/tn/league/kisl/partner/ (extract)
11. Swimcloud, Germany top swimmers https://www.swimcloud.com/country/ger/swimmers/ ; German Swimming Federation team page https://www.swimcloud.com/team/10006501/rankings/ ; European meet example https://www.swimcloud.com/results/289937/ (extract, search listings)
12. HY-TEK Meet Manager user guide, "Export Results to Swimcloud". https://hytek.active.com/user_guides_html/swmm7/export-results-to-swimcloud.htm
13. COPPA Rule, 16 CFR § 312.2 (Definitions). https://www.law.cornell.edu/cfr/text/16/312.2
14. *Sorrell v. IMS Health Inc.*, 564 U.S. 552 (2011). https://www.law.cornell.edu/supremecourt/text/10-779
15. *C.B.C. Distribution & Marketing v. Major League Baseball Advanced Media*, 505 F.3d 818 (8th Cir. 2007). https://ecf.ca8.uscourts.gov/opndir/07/10/063357P.pdf
16. *Feist Publications v. Rural Telephone Service*, 499 U.S. 340 (1991). https://www.law.cornell.edu/supremecourt/text/499/340
17. GDPR Art. 2 https://gdpr-info.eu/art-2-gdpr/ ; Recital 18 https://gdpr-info.eu/recitals/no-18/
18. GDPR Art. 3 https://gdpr-info.eu/art-3-gdpr/ ; Art. 27 https://gdpr-info.eu/art-27-gdpr/
19. GDPR Art. 6 https://gdpr-info.eu/art-6-gdpr/ ; Recital 38 https://gdpr-info.eu/recitals/no-38/ ; Recital 47 https://gdpr-info.eu/recitals/no-47/
20. GDPR Art. 14. https://gdpr-info.eu/art-14-gdpr/
21. GDPR Art. 17 https://gdpr-info.eu/art-17-gdpr/ ; Art. 21 https://gdpr-info.eu/art-21-gdpr/
22. GDPR Art. 35. https://gdpr-info.eu/art-35-gdpr/
23. GDPR Art. 85. https://gdpr-info.eu/art-85-gdpr/
24. CJEU, C-621/22 *Koninklijke Nederlandse Lawn Tennisbond v Autoriteit Persoonsgegevens*, 4 Oct 2024, ECLI:EU:C:2024:858. https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=CELEX:62022CJ0621
25. CJEU (GC), C-439/19 *B v Latvijas Republikas Saeima*, 22 June 2021, ECLI:EU:C:2021:504. https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=CELEX:62019CJ0439
26. CJEU, C-212/13 *Ryneš*, 11 Dec 2014, ECLI:EU:C:2014:2428. https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=CELEX:62013CJ0212
27. CJEU, C-101/01 *Lindqvist*, 6 Nov 2003. https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=CELEX:62001CJ0101
28. CJEU (GC), C-25/17 *Jehovan todistajat*, 10 July 2018. https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=CELEX:62017CJ0025
29. CJEU Press Release No 103/26, C-474/24 *NADA Austria and Others*, 14 July 2026. https://curia.europa.eu/site/upload/docs/application/pdf/2026-07/cp260103en.pdf
30. ECtHR (GC), *Satakunnan Markkinapörssi Oy and Satamedia Oy v. Finland*, no. 931/13, 27 June 2017. https://hudoc.echr.coe.int/eng?i=001-175121
31. EDPB, Guidelines 07/2020 on the concepts of controller and processor, v2.1. https://www.edpb.europa.eu/system/files/2023-10/edpb_guidelines_202007_controllerprocessor_final_en.pdf
32. LfDI Baden-Württemberg, "Datenschutz im Verein nach der DS-GVO" (Orientierungshilfe), Stand 24.06.2020. https://www.baden-wuerttemberg.datenschutz.de/wp-content/uploads/2018/03/OH-Datenschutz-im-Verein-nach-der-DSGVO.pdf
33. Hessischer Beauftragter für Datenschutz und Informationsfreiheit, "Datenschutz im Verein", Stand 13.06.2018. https://datenschutz.hessen.de/sites/datenschutz.hessen.de/files/2022-08/20180613_datenschutz_im_verein_1.pdf
34. DFB, "Datenschutz im Fußball" (section on FUSSBALL.DE). https://www.dfb.de/datenschutz-im-fussball
35. BGH, judgment of 23.06.2009, VI ZR 196/08 (*spickmich.de*). https://lexetius.com/2009,1764
36. Medienstaatsvertrag § 23. https://www.gesetze-bayern.de/Content/Document/MStV-23
37. DSV, Wettkampfbestimmungen – Allgemeiner Teil (WB-AT), Fassung 30.11.2024. https://www.dsv.de/_cache/downloads/9580-54ecb43e72/cms/06-Service/Regelwerke/DSV/2024.11.30_WB-AT.pdf
38. DSV, Wettkampfbestimmungen – Fachteil Schwimmen (WB-FT SW), Fassung 12.03.2023. https://www.dsv.de/_cache/downloads/6078-44a02c3793/cms/02-Aktuelles/Schwimmen/Downloads/WB-Fachteil_Schwimmen_Fassung_Maerz_2023.pdf
39. DSV, "Teilnahme an Wettkampfveranstaltungen – Informationen zum Datenschutz", Juni 2025. https://www.dsv.de/_cache/downloads/9166-843af75eab/cms/DSV_Datenschutz_Informationen---Teilnahme-an-Wettkampfveranstaltungen.pdf
40. DSV, "Informationen gemäß Art. 13 DSGVO zum Bereich Lizenzwesen" (INF_13_Lizenz 9/2022). https://www.dsv.de/_cache/downloads/9423-2b8bf2f62b/cms/06-Service/Lizenzwesen/Information-Datenschutz-Lizenzwesen.pdf
41. swimrankings.net, Terms. https://www.swimrankings.net/index.php?page=terms (extract)
42. Swim Wiki (swimrankings), FAQ, last modified 7 Feb 2016. https://wiki.swimrankings.net/index.php/swimrankings:Frequently_Asked_Questions_(FAQ)
43. Directive 96/9/EC on the legal protection of databases. https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=CELEX:31996L0009
44. UrhG § 87a https://www.gesetze-im-internet.de/urhg/__87a.html ; § 87b https://www.gesetze-im-internet.de/urhg/__87b.html
45. CJEU (GC), C-203/02 *British Horseracing Board v William Hill*, 9 Nov 2004. https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=CELEX:62002CJ0203
46. CJEU (GC), C-444/02 *Fixtures Marketing v OPAP*, 9 Nov 2004. https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=CELEX:62002CJ0444
47. CJEU, C-762/19 *CV-Online Latvia v Melons*, 3 June 2021. https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=CELEX:62019CJ0762
