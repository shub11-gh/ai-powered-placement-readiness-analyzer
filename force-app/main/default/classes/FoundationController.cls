/**
 * Foundations: the core areas every student builds first, whatever role they aim for
 * (programming, DSA, DBMS and SQL, core CS, aptitude, communication).
 *  - getFoundations: test score per area against one target level (Custom Label
 *    Foundations_Target_Level, 65 to start). Shown as "Your foundations" to Foundation-track
 *    students and as "Basics check" to Placement-track students, so a good overall score
 *    cannot hide a weak basic.
 *  - getHome: the Foundation-track home page (aptitude baseline and roles to explore).
 *    Role skills come next once every foundation area reaches the target level.
 */
public without sharing class FoundationController {

    // A semester is about this long; after it, the page suggests retaking the aptitude check.
    @TestVisible private static final Integer RETAKE_AFTER_DAYS = 120;
    private static final Integer DEFAULT_ROLES = 3;
    @TestVisible private static final Integer DEFAULT_TARGET = 65;

    // The foundation areas, in the order a student should build them: code, label, Assessment_Category__c, topics.
    @TestVisible
    private static final List<List<String>> AREAS = new List<List<String>>{
        new List<String>{ 'programming', 'Programming', 'Programming', 'Syntax, control flow, functions' },
        new List<String>{ 'dsa', 'Data structures and algorithms', 'Data Structures and Algorithms', 'Arrays, lists, trees, sorting, searching' },
        new List<String>{ 'dbms', 'DBMS and SQL', 'DBMS and SQL', 'Tables, keys, joins, normalisation' },
        new List<String>{ 'corecs', 'Core CS', 'Technical Fundamentals', 'Operating systems, networks, OOP' },
        new List<String>{ 'aptitude', 'Aptitude', 'Aptitude', 'Quantitative, logical and verbal reasoning' },
        new List<String>{ 'communication', 'Communication', 'Communication', 'Reading, writing and speaking' }
    };

    public static final String AREA_STRONG = 'Strong';
    public static final String AREA_NEEDS_WORK = 'Needs work';
    public static final String AREA_NOT_TAKEN = 'Not taken';
    public static final String AREA_NO_TEST = 'No test yet';

    public class Foundations {
        @AuraEnabled public List<Area> areas { get; set; }
        @AuraEnabled public Integer target { get; set; }
        @AuraEnabled public Integer areasMet { get; set; }
        @AuraEnabled public Integer areasWithTests { get; set; }
        @AuraEnabled public Boolean allMet { get; set; }
    }

    public class Area {
        @AuraEnabled public String code { get; set; }
        @AuraEnabled public String label { get; set; }
        @AuraEnabled public String topics { get; set; }
        @AuraEnabled public Decimal score { get; set; }
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public Id assessmentId { get; set; }
        @AuraEnabled public Integer testsTaken { get; set; }
        @AuraEnabled public Boolean isNext { get; set; }
    }

    /** The signed-in student's foundation areas. */
    @AuraEnabled
    public static Foundations getFoundations() {
        Id sid = PortalController.ownProfileId();
        if (sid == null) {
            throw new AuraHandledException('This page is for student accounts.');
        }
        return foundationsFor(sid);
    }

    /** Position of a test category in the foundations order; other categories come after. */
    public static Integer categoryRank(String category) {
        for (Integer i = 0; i < AREAS.size(); i++) {
            if (AREAS[i][2] == category) {
                return i;
            }
        }
        return AREAS.size();
    }

    public static Integer targetLevel() {
        try {
            Integer t = Integer.valueOf(System.Label.Foundations_Target_Level.trim());
            return (t >= 1 && t <= 100) ? t : DEFAULT_TARGET;
        } catch (Exception e) {
            return DEFAULT_TARGET;
        }
    }

    @TestVisible
    private static Foundations foundationsFor(Id sid) {
        Set<String> categories = new Set<String>();
        for (List<String> def : AREAS) {
            categories.add(def[2]);
        }
        // Latest attempt per test, as in the readiness score, then averaged per area.
        Map<String, List<Decimal>> scores = new Map<String, List<Decimal>>();
        Map<String, Set<Id>> taken = new Map<String, Set<Id>>();
        for (Assessment_Result__c r : [
            SELECT Assessment__c, Assessment__r.Assessment_Category__c, Assessment_Percentage__c
            FROM Assessment_Result__c
            WHERE Student_Profile__c = :sid AND Assessment__r.Assessment_Category__c IN :categories
              AND Assessment_Percentage__c != null
            ORDER BY Attempt_Date__c DESC NULLS LAST, CreatedDate DESC
        ]) {
            String cat = r.Assessment__r.Assessment_Category__c;
            if (!taken.containsKey(cat)) {
                taken.put(cat, new Set<Id>());
                scores.put(cat, new List<Decimal>());
            }
            if (taken.get(cat).add(r.Assessment__c)) {
                scores.get(cat).add(Math.min(100.0, Math.max(0.0, r.Assessment_Percentage__c)));
            }
        }
        // A test to offer for each area: one not taken yet if there is one.
        Map<String, Id> offer = new Map<String, Id>();
        Map<String, Id> anyTest = new Map<String, Id>();
        for (Assessment__c t : [
            SELECT Id, Assessment_Category__c FROM Assessment__c
            WHERE Is_Active__c = true AND Assessment_Category__c IN :categories
              AND Id IN (SELECT Assessment__c FROM Assessment_Question__c WHERE Is_Active__c = true)
            ORDER BY Name
        ]) {
            String cat = t.Assessment_Category__c;
            if (!anyTest.containsKey(cat)) {
                anyTest.put(cat, t.Id);
            }
            if (!offer.containsKey(cat) && (taken.get(cat) == null || !taken.get(cat).contains(t.Id))) {
                offer.put(cat, t.Id);
            }
        }

        Foundations f = new Foundations();
        f.target = targetLevel();
        f.areas = new List<Area>();
        f.areasMet = 0;
        f.areasWithTests = 0;
        Boolean nextFound = false;
        Integer testable = 0;
        Integer testableMet = 0;
        for (List<String> def : AREAS) {
            String cat = def[2];
            Area area = new Area();
            area.code = def[0];
            area.label = def[1];
            area.topics = def[3];
            List<Decimal> s = scores.get(cat);
            area.testsTaken = s == null ? 0 : s.size();
            if (s != null && !s.isEmpty()) {
                Decimal total = 0;
                for (Decimal v : s) {
                    total += v;
                }
                area.score = (total / s.size()).setScale(0, RoundingMode.HALF_UP);
            }
            area.assessmentId = offer.containsKey(cat) ? offer.get(cat) : anyTest.get(cat);
            if (area.assessmentId != null) {
                f.areasWithTests++;
            }
            if (area.score == null) {
                area.status = area.assessmentId == null ? AREA_NO_TEST : AREA_NOT_TAKEN;
            } else if (area.score >= f.target) {
                area.status = AREA_STRONG;
                f.areasMet++;
            } else {
                area.status = AREA_NEEDS_WORK;
            }
            // An area with no test cannot hold a student back.
            if (area.assessmentId != null || area.score != null) {
                testable++;
                if (area.status == AREA_STRONG) {
                    testableMet++;
                }
            }
            area.isNext = false;
            if (!nextFound && area.assessmentId != null && area.status != AREA_STRONG) {
                area.isNext = true;
                nextFound = true;
            }
            f.areas.add(area);
        }
        f.allMet = testable > 0 && testable == testableMet;
        return f;
    }

    public class Home {
        @AuraEnabled public List<String> interests { get; set; }
        @AuraEnabled public List<RoleView> roles { get; set; }
        @AuraEnabled public List<Attempt> aptitude { get; set; }
        @AuraEnabled public Decimal latestAptitude { get; set; }
        @AuraEnabled public Decimal aptitudeChange { get; set; }
        @AuraEnabled public Integer daysSinceAptitude { get; set; }
        @AuraEnabled public Boolean retakeDue { get; set; }
        @AuraEnabled public Id aptitudeTestId { get; set; }
        @AuraEnabled public Boolean placementsClose { get; set; }
        @AuraEnabled public Decimal graduationYear { get; set; }
        @AuraEnabled public Boolean rolesChosen { get; set; }
    }

    public class RoleView {
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String description { get; set; }
        @AuraEnabled public List<SkillView> skills { get; set; }
        @AuraEnabled public Integer have { get; set; }
    }

    public class SkillView {
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public Boolean have { get; set; }
    }

    public class Attempt {
        @AuraEnabled public Date takenOn { get; set; }
        @AuraEnabled public Decimal score { get; set; }
        @AuraEnabled public String testName { get; set; }
    }

    @AuraEnabled
    public static Home getHome() {
        Id sid = PortalController.ownProfileId();
        if (sid == null) {
            throw new AuraHandledException('This page is for student accounts.');
        }
        Student_Profile__c p = [
            SELECT Interests__c, Explore_Roles__c, Graduation_Year__c
            FROM Student_Profile__c WHERE Id = :sid
        ];
        Home h = new Home();
        h.interests = SetupWizardController.splitList(p.Interests__c);
        h.graduationYear = p.Graduation_Year__c;
        h.placementsClose = SetupWizardController.suggestTrack(p.Graduation_Year__c, Date.today())
            == SetupWizardController.TRACK_PLACEMENT;

        // Skills the student already lists (any status), to tick them off on each role.
        Set<String> owned = new Set<String>();
        for (Skill__c sk : [SELECT Skill_Name__c FROM Skill__c WHERE Student_Profile__c = :sid AND Evidence_Status__c != 'Rejected']) {
            if (sk.Skill_Name__c != null) {
                owned.add(sk.Skill_Name__c.trim().toLowerCase());
            }
        }
        Set<String> chosen = new Set<String>(SetupWizardController.splitList(p.Explore_Roles__c));
        h.rolesChosen = !chosen.isEmpty();
        h.roles = new List<RoleView>();
        // No roles picked: show the best matches for their interests, never an empty page.
        Integer shown = 0;
        for (SetupWizardController.RoleCard c : SetupWizardController.roleCards(new Set<String>(h.interests))) {
            if (h.rolesChosen ? !chosen.contains(c.name) : shown >= DEFAULT_ROLES) {
                continue;
            }
            shown++;
            RoleView v = new RoleView();
            v.name = c.name;
            v.description = c.description;
            v.skills = new List<SkillView>();
            v.have = 0;
            for (String s : c.skills) {
                SkillView sv = new SkillView();
                sv.name = s;
                sv.have = owned.contains(s.trim().toLowerCase());
                if (sv.have) {
                    v.have++;
                }
                v.skills.add(sv);
            }
            h.roles.add(v);
        }

        h.aptitude = new List<Attempt>();
        for (Assessment_Result__c r : [
            SELECT Assessment_Percentage__c, CreatedDate, Assessment__r.Name
            FROM Assessment_Result__c
            WHERE Student_Profile__c = :sid AND Assessment__r.Assessment_Category__c = 'Aptitude'
              AND Assessment_Percentage__c != null
            ORDER BY CreatedDate ASC LIMIT 50
        ]) {
            Attempt a = new Attempt();
            a.takenOn = r.CreatedDate.date();
            a.score = r.Assessment_Percentage__c.setScale(0, RoundingMode.HALF_UP);
            a.testName = r.Assessment__r.Name;
            h.aptitude.add(a);
        }
        if (!h.aptitude.isEmpty()) {
            Attempt first = h.aptitude[0];
            Attempt last = h.aptitude[h.aptitude.size() - 1];
            h.latestAptitude = last.score;
            h.aptitudeChange = h.aptitude.size() > 1 ? last.score - first.score : null;
            h.daysSinceAptitude = last.takenOn.daysBetween(Date.today());
        }
        h.retakeDue = h.aptitude.isEmpty() || h.daysSinceAptitude >= RETAKE_AFTER_DAYS;

        List<Assessment__c> tests = [
            SELECT Id FROM Assessment__c
            WHERE Is_Active__c = true AND Assessment_Category__c = 'Aptitude'
            ORDER BY Name LIMIT 1
        ];
        h.aptitudeTestId = tests.isEmpty() ? null : tests[0].Id;
        return h;
    }
}
