/**
 * Role-specific placement readiness, ported from the PlaceReady Python engine
 * (placeready/app/scoring.py) and adapted to the Salesforce data model.
 *
 *  1. Six dimension scores (0-100) from evidence:
 *       coding, sql, aptitude, corecs, communication  <- latest attempt of each
 *         assessment (70%) blended with mentor-verified skills (30%)
 *       profile <- CGPA, verified projects / internships / certifications, GitHub, LinkedIn
 *  2. Readiness = sum(weight x score) / sum(weight) over the dimensions that have
 *     evidence, with the weights of the student's target role (Readiness_Role_Profile__mdt).
 *     Coverage = share of the role weight that has evidence.
 *  3. Band from Readiness_Band__mdt. Ready and Almost Ready need evidence for at least
 *     MIN_COVERAGE of the role; below that the band is Provisional. Gaps = dimensions below the role's required level,
 *     ranked by weight x shortfall.
 *
 * Every calculation is stored as a Readiness_Assessment__c snapshot with its inputs
 * (Explanation__c), so a score can always be reproduced and a trend shown.
 *
 * Runs without sharing on purpose: it is a system calculation triggered by a student's
 * own action (e.g. submitting a test) and must read and write the whole profile.
 */
public without sharing class ReadinessScoringService {

    public static final String SCORING_VERSION = 'rules-v2.1';
    public static final String BAND_NOT_ASSESSED = 'Not Assessed';
    // Students on the Foundation track (placements two or more years away) get no score or band.
    public static final String BAND_FOUNDATION = 'Foundation';
    // A good score that rests on too little evidence. Low scores keep their band, so a
    // student who needs help is still flagged and their mentor is still alerted.
    public static final String BAND_PROVISIONAL = 'Provisional';
    public static final Decimal MIN_COVERAGE = 50;
    private static final Set<String> BANDS_NEEDING_COVERAGE = new Set<String>{ 'Ready', 'Almost Ready' };

    public static final List<String> DIMENSIONS = new List<String>{
        'coding', 'sql', 'aptitude', 'corecs', 'communication', 'profile'
    };

    public static final Map<String, String> DIMENSION_LABELS = new Map<String, String>{
        'coding' => 'Coding & Problem Solving',
        'sql' => 'DBMS / SQL',
        'aptitude' => 'Aptitude',
        'corecs' => 'Core CS Fundamentals',
        'communication' => 'Communication',
        'profile' => 'Profile Strength'
    };

    @TestVisible
    private static final Map<String, String> ASSESSMENT_CATEGORY_DIM = new Map<String, String>{
        'Programming' => 'coding',
        'Data Structures and Algorithms' => 'coding',
        'DBMS and SQL' => 'sql',
        'Aptitude' => 'aptitude',
        'Communication' => 'communication',
        'Technical Fundamentals' => 'corecs'
    };

    @TestVisible
    private static final Map<String, String> SKILL_CATEGORY_DIM = new Map<String, String>{
        'Programming' => 'coding',
        'Data Structures and Algorithms' => 'coding',
        'Problem Solving' => 'coding',
        'Database' => 'sql',
        'Data Analytics' => 'sql',
        'Aptitude' => 'aptitude',
        'Communication' => 'communication',
        'Cloud Computing' => 'corecs',
        'Software Testing' => 'corecs'
    };

    private static final Decimal ASSESSMENT_SHARE = 0.7;
    private static final Decimal SKILL_SHARE = 0.3;

    // ------------------------------------------------------------------ config

    public class RoleProfile {
        public String name;
        public Map<String, Decimal> weights = new Map<String, Decimal>();
        public Map<String, Decimal> required = new Map<String, Decimal>();
    }

    private static Map<String, RoleProfile> cachedRoles;
    private static List<Readiness_Band__mdt> cachedBands;

    public static Map<String, RoleProfile> getRoles() {
        if (cachedRoles != null) {
            return cachedRoles;
        }
        cachedRoles = new Map<String, RoleProfile>();
        for (Readiness_Role_Profile__mdt r : Readiness_Role_Profile__mdt.getAll().values()) {
            RoleProfile p = new RoleProfile();
            p.name = r.Role_Name__c;
            put(p, 'coding', r.Coding_Weight__c, r.Coding_Required__c);
            put(p, 'sql', r.SQL_Weight__c, r.SQL_Required__c);
            put(p, 'aptitude', r.Aptitude_Weight__c, r.Aptitude_Required__c);
            put(p, 'corecs', r.Core_CS_Weight__c, r.Core_CS_Required__c);
            put(p, 'communication', r.Communication_Weight__c, r.Communication_Required__c);
            put(p, 'profile', r.Profile_Weight__c, r.Profile_Required__c);
            cachedRoles.put(p.name, p);
        }
        return cachedRoles;
    }

    private static void put(RoleProfile p, String dim, Decimal weight, Decimal requiredLevel) {
        p.weights.put(dim, weight == null ? 0.0 : weight);
        p.required.put(dim, requiredLevel == null ? 60.0 : requiredLevel);
    }

    public static String bandFor(Decimal score) {
        if (score == null) {
            return BAND_NOT_ASSESSED;
        }
        if (cachedBands == null) {
            // getAll() works for every user. A SOQL query on custom metadata fails for users
            // without explicit access to the type, which broke student dashboards.
            cachedBands = new List<Readiness_Band__mdt>();
            for (Readiness_Band__mdt b : Readiness_Band__mdt.getAll().values()) {
                Decimal min = b.Min_Score__c == null ? 0.0 : b.Min_Score__c;
                Integer i = 0;
                while (i < cachedBands.size()
                       && (cachedBands[i].Min_Score__c == null ? 0.0 : cachedBands[i].Min_Score__c) >= min) {
                    i++;
                }
                if (i == cachedBands.size()) {
                    cachedBands.add(b);
                } else {
                    cachedBands.add(i, b);
                }
            }
        }
        for (Readiness_Band__mdt b : cachedBands) {
            if (score >= (b.Min_Score__c == null ? 0.0 : b.Min_Score__c)) {
                return b.MasterLabel;
            }
        }
        return cachedBands.isEmpty() ? null : cachedBands[cachedBands.size() - 1].MasterLabel;
    }

    /** Band for a score, held back as Provisional when a good score covers too little of the role. */
    @TestVisible
    private static String bandFor(Decimal score, Decimal coverage) {
        String band = bandFor(score);
        return BANDS_NEEDING_COVERAGE.contains(band) && (coverage == null || coverage < MIN_COVERAGE)
            ? BAND_PROVISIONAL : band;
    }

    // ------------------------------------------------------------------ result types

    public class Gap {
        public String dimension;
        public String label;
        public Decimal score;      // null = not assessed yet
        public Decimal required;
        public Decimal shortfall;
        public Decimal severity;
        public String note;
    }

    public class RoleResult {
        public String role;
        public Decimal readiness;
        public Decimal fit;
        public Decimal coverage;
    }

    public class Result {
        public Id studentId;
        public String role;
        public String roleSource;  // 'target' or 'best-fit'
        public Decimal score;
        public String band;
        public Decimal coverage;
        public Map<String, Decimal> dimensions = new Map<String, Decimal>();
        public Map<String, Map<String, Object>> inputs = new Map<String, Map<String, Object>>();
        public List<Gap> gaps = new List<Gap>();
        public List<RoleResult> roles = new List<RoleResult>();
        public String version = SCORING_VERSION;
    }

    // ------------------------------------------------------------------ public API

    /** Recalculates, stores a snapshot when the result changed, and updates each profile. */
    public static Map<Id, Result> recalculate(Set<Id> studentIds) {
        Map<Id, Result> results = calculate(studentIds);
        if (results.isEmpty()) {
            return results;
        }

        Map<Id, Student_Profile__c> current = new Map<Id, Student_Profile__c>([
            SELECT Id, Readiness_Score__c, Readiness_Band__c, Readiness_Role__c, Readiness_Coverage__c
            FROM Student_Profile__c WHERE Id IN :results.keySet()
        ]);

        List<Readiness_Assessment__c> snapshots = new List<Readiness_Assessment__c>();
        List<Student_Profile__c> profiles = new List<Student_Profile__c>();
        Set<Id> newlyAtRisk = new Set<Id>();
        Datetime now = Datetime.now();

        for (Result r : results.values()) {
            Student_Profile__c before = current.get(r.studentId);
            Boolean changed = before == null ||
                before.Readiness_Score__c != r.score ||
                before.Readiness_Band__c != r.band ||
                before.Readiness_Role__c != r.role ||
                before.Readiness_Coverage__c != r.coverage;
            if (!changed) {
                continue;
            }
            profiles.add(new Student_Profile__c(
                Id = r.studentId,
                Readiness_Score__c = r.score,
                Readiness_Band__c = r.band,
                Readiness_Coverage__c = r.coverage,
                Readiness_Role__c = r.role,
                Last_Readiness_Assessment__c = now
            ));
            if (r.score != null) {
                snapshots.add(toSnapshot(r, now));
            }
            if (r.band == ReadinessAlerts.AT_RISK &&
                (before == null || before.Readiness_Band__c != ReadinessAlerts.AT_RISK)) {
                newlyAtRisk.add(r.studentId);
            }
        }

        if (!profiles.isEmpty()) {
            update as system profiles;
        }
        if (!snapshots.isEmpty()) {
            insert as system snapshots;
        }
        if (!newlyAtRisk.isEmpty()) {
            ReadinessAlerts.notifyAtRisk(newlyAtRisk);
        }
        return results;
    }

    /** Pure calculation, no DML. */
    public static Map<Id, Result> calculate(Set<Id> studentIds) {
        Map<Id, Result> results = new Map<Id, Result>();
        if (studentIds == null || studentIds.isEmpty()) {
            return results;
        }

        Map<Id, Student_Profile__c> students = new Map<Id, Student_Profile__c>([
            SELECT Id, CGPA__c, CGPA_Status__c, GitHub_URL__c, LinkedIn_URL__c, Target_Job_Role__c, Track__c
            FROM Student_Profile__c WHERE Id IN :studentIds
        ]);

        Map<Id, Map<String, List<Decimal>>> assessmentScores = latestAssessmentScores(students.keySet());
        Map<Id, Map<String, Decimal[]>> skillScores = verifiedSkillScores(students.keySet());
        Map<Id, Map<String, Decimal>> achievements = achievementCounts(students.keySet());

        for (Student_Profile__c s : students.values()) {
            // A CGPA the mentor did not accept does not count until the student corrects it.
            // (Only this copy in memory changes; the record keeps the value.)
            if (s.CGPA_Status__c == 'Rejected') {
                s.CGPA__c = null;
            }
            Result r = new Result();
            r.studentId = s.Id;

            Map<String, List<Decimal>> byDimA = assessmentScores.get(s.Id);
            Map<String, Decimal[]> byDimS = skillScores.get(s.Id);

            for (String dim : DIMENSIONS) {
                if (dim == 'profile') {
                    continue;
                }
                Decimal a = average(byDimA == null ? null : byDimA.get(dim));
                Decimal sk = null;
                Decimal[] acc = byDimS == null ? null : byDimS.get(dim);
                if (acc != null && acc[1] > 0) {
                    sk = acc[0] / acc[1];
                }
                Decimal value = (a != null && sk != null) ? ASSESSMENT_SHARE * a + SKILL_SHARE * sk
                    : (a != null ? a : sk);
                r.dimensions.put(dim, round(value));
                r.inputs.put(dim, new Map<String, Object>{
                    'assessmentAverage' => round(a),
                    'assessmentsCounted' => byDimA == null || byDimA.get(dim) == null ? 0 : byDimA.get(dim).size(),
                    'verifiedSkillAverage' => round(sk)
                });
            }

            Map<String, Decimal> ach = achievements.get(s.Id);
            r.dimensions.put('profile', profileScore(s, ach));
            r.inputs.put('profile', new Map<String, Object>{
                'cgpa' => s.CGPA__c,
                'projects' => ach == null ? 0.0 : ach.get('Project'),
                'internships' => ach == null ? 0.0 : ach.get('Internship'),
                'certifications' => ach == null ? 0.0 : ach.get('Certification'),
                'github' => String.isNotBlank(s.GitHub_URL__c),
                'linkedin' => String.isNotBlank(s.LinkedIn_URL__c)
            });

            scoreAgainstRoles(r, s.Target_Job_Role__c);
            if (s.Track__c == BAND_FOUNDATION) {
                // Area scores are still worked out (the coordinator heatmap leaves them out),
                // but there is no readiness score, band or gap list until the Placement track.
                r.score = null;
                r.coverage = null;
                r.band = BAND_FOUNDATION;
                r.gaps = new List<Gap>();
            }
            results.put(s.Id, r);
        }
        return results;
    }

    // ------------------------------------------------------------------ scoring

    @TestVisible
    private static void scoreAgainstRoles(Result r, String targetRole) {
        Map<String, RoleProfile> roles = getRoles();

        RoleResult best = null;
        for (RoleProfile p : roles.values()) {
            RoleResult rr = roleResult(p, r.dimensions);
            r.roles.add(rr);
            if (rr.fit != null && (best == null || rr.fit > best.fit)) {
                best = rr;
            }
        }

        RoleProfile chosen = roles.get(targetRole);
        r.roleSource = 'target';
        if (chosen == null) {
            chosen = best == null ? null : roles.get(best.role);
            r.roleSource = 'best-fit';
        }
        if (chosen == null) {
            r.band = BAND_NOT_ASSESSED;
            r.coverage = 0;
            return;
        }

        RoleResult picked = roleResult(chosen, r.dimensions);
        r.role = chosen.name;
        r.score = picked.readiness;
        r.coverage = picked.coverage;
        r.band = bandFor(r.score, r.coverage);
        r.gaps = gapsFor(chosen, r.dimensions);
    }

    @TestVisible
    private static RoleResult roleResult(RoleProfile p, Map<String, Decimal> dims) {
        RoleResult rr = new RoleResult();
        rr.role = p.name;
        Decimal wAvail = 0;
        Decimal wAll = 0;
        Decimal weighted = 0;
        Decimal fitSum = 0;
        for (String d : DIMENSIONS) {
            Decimal w = p.weights.get(d);
            wAll += w;
            Decimal v = dims.get(d);
            if (v == null) {
                continue;
            }
            wAvail += w;
            weighted += w * v;
            Decimal req = p.required.get(d);
            fitSum += w * (req > 0 ? Math.min(v / req, 1.0) : 1.0);
        }
        if (wAvail == 0) {
            rr.coverage = 0;
            return rr;
        }
        rr.readiness = round(weighted / wAvail);
        rr.fit = round(fitSum / wAvail * 100);
        rr.coverage = wAll == 0 ? 0.0 : (wAvail / wAll * 100).setScale(0, RoundingMode.HALF_UP);
        return rr;
    }

    @TestVisible
    private static List<Gap> gapsFor(RoleProfile p, Map<String, Decimal> dims) {
        List<Gap> gaps = new List<Gap>();
        for (String d : DIMENSIONS) {
            Decimal w = p.weights.get(d);
            Decimal req = p.required.get(d);
            Decimal v = dims.get(d);
            if (v != null && v >= req) {
                continue;
            }
            Gap g = new Gap();
            g.dimension = d;
            g.label = DIMENSION_LABELS.get(d);
            g.score = v;
            g.required = req;
            g.shortfall = v == null ? req : round(req - v);
            g.severity = round(w * g.shortfall);
            g.note = v == null
                ? (d == 'profile'
                    ? 'Complete your profile: CGPA, projects, internships, certifications.'
                    : 'Not assessed yet. Take a ' + g.label + ' assessment to include it.')
                : String.valueOf(g.shortfall.setScale(0, RoundingMode.HALF_UP)) +
                  ' points below the ' + p.name + ' benchmark of ' + req.setScale(0) + '.';
            gaps.add(g);
        }
        // Highest severity first (simple insertion sort; at most six items).
        for (Integer i = 1; i < gaps.size(); i++) {
            Gap key = gaps[i];
            Integer j = i - 1;
            while (j >= 0 && gaps[j].severity < key.severity) {
                gaps[j + 1] = gaps[j];
                j--;
            }
            gaps[j + 1] = key;
        }
        return gaps;
    }

    /** 0-100 from CGPA (30), projects (20), internships (20), certifications (20), GitHub (5), LinkedIn (5). */
    @TestVisible
    private static Decimal profileScore(Student_Profile__c s, Map<String, Decimal> ach) {
        Decimal projects = ach == null ? 0.0 : ach.get('Project');
        Decimal internships = ach == null ? 0.0 : ach.get('Internship');
        Decimal certs = ach == null ? 0.0 : ach.get('Certification');
        if (s.CGPA__c == null && projects + internships + certs == 0) {
            return null;
        }
        Decimal score = (s.CGPA__c == null ? 0.0 : s.CGPA__c) / 10 * 30;
        score += Math.min(projects, 3.0) / 3 * 20;
        score += Math.min(internships, 2.0) / 2 * 20;
        score += Math.min(certs, 3.0) / 3 * 20;
        score += String.isNotBlank(s.GitHub_URL__c) ? 5 : 0;
        score += String.isNotBlank(s.LinkedIn_URL__c) ? 5 : 0;
        return round(Math.max(0.0, Math.min(100.0, score)));
    }

    // ------------------------------------------------------------------ evidence queries

    /** Latest attempt (percentage) of each assessment, grouped by dimension. */
    private static Map<Id, Map<String, List<Decimal>>> latestAssessmentScores(Set<Id> ids) {
        Map<Id, Map<String, List<Decimal>>> out = new Map<Id, Map<String, List<Decimal>>>();
        Set<String> seen = new Set<String>();
        for (Assessment_Result__c ar : [
            SELECT Student_Profile__c, Assessment__c, Assessment__r.Assessment_Category__c,
                   Assessment_Percentage__c
            FROM Assessment_Result__c
            WHERE Student_Profile__c IN :ids AND Assessment__c != null
            ORDER BY Attempt_Date__c DESC NULLS LAST, CreatedDate DESC
        ]) {
            String key = ar.Student_Profile__c + ':' + ar.Assessment__c;
            if (seen.contains(key)) {
                continue; // an older attempt of the same test
            }
            seen.add(key);
            String dim = ASSESSMENT_CATEGORY_DIM.get(ar.Assessment__r.Assessment_Category__c);
            if (dim == null || ar.Assessment_Percentage__c == null) {
                continue;
            }
            if (!out.containsKey(ar.Student_Profile__c)) {
                out.put(ar.Student_Profile__c, new Map<String, List<Decimal>>());
            }
            Map<String, List<Decimal>> m = out.get(ar.Student_Profile__c);
            if (!m.containsKey(dim)) {
                m.put(dim, new List<Decimal>());
            }
            m.get(dim).add(Math.min(100.0, Math.max(0.0, ar.Assessment_Percentage__c)));
        }
        return out;
    }

    /** Weighted proficiency per dimension: Verified skills count fully, Partially Verified half. */
    private static Map<Id, Map<String, Decimal[]>> verifiedSkillScores(Set<Id> ids) {
        Map<Id, Map<String, Decimal[]>> out = new Map<Id, Map<String, Decimal[]>>();
        for (Skill__c sk : [
            SELECT Student_Profile__c, Skill_Category__c, Proficiency_Score__c, Evidence_Status__c
            FROM Skill__c
            WHERE Student_Profile__c IN :ids
              AND Proficiency_Score__c != null
              AND Evidence_Status__c IN ('Verified', 'Partially Verified')
        ]) {
            String dim = SKILL_CATEGORY_DIM.get(sk.Skill_Category__c);
            if (dim == null) {
                continue;
            }
            Decimal weight = sk.Evidence_Status__c == 'Verified' ? 1.0 : 0.5;
            if (!out.containsKey(sk.Student_Profile__c)) {
                out.put(sk.Student_Profile__c, new Map<String, Decimal[]>());
            }
            Map<String, Decimal[]> m = out.get(sk.Student_Profile__c);
            if (!m.containsKey(dim)) {
                m.put(dim, new Decimal[]{ 0.0, 0.0 });
            }
            m.get(dim)[0] += weight * sk.Proficiency_Score__c;
            m.get(dim)[1] += weight;
        }
        return out;
    }

    /** Verified achievements count 1, pending ones 0.5 (unverified evidence is discounted). */
    private static Map<Id, Map<String, Decimal>> achievementCounts(Set<Id> ids) {
        Map<Id, Map<String, Decimal>> out = new Map<Id, Map<String, Decimal>>();
        for (Student_Achievement__c a : [
            SELECT Student_Profile__c, Achievement_Type__c, Verification_Status__c
            FROM Student_Achievement__c
            WHERE Student_Profile__c IN :ids AND Achievement_Type__c != null
        ]) {
            Decimal credit = a.Verification_Status__c == 'Verified' ? 1.0
                : (a.Verification_Status__c == 'Pending Verification' ||
                   a.Verification_Status__c == 'Partially Verified' ? 0.5 : 0.0);
            if (!out.containsKey(a.Student_Profile__c)) {
                out.put(a.Student_Profile__c, new Map<String, Decimal>{
                    'Project' => 0.0, 'Internship' => 0.0, 'Certification' => 0.0
                });
            }
            Map<String, Decimal> m = out.get(a.Student_Profile__c);
            if (m.containsKey(a.Achievement_Type__c)) {
                m.put(a.Achievement_Type__c, m.get(a.Achievement_Type__c) + credit);
            }
        }
        return out;
    }

    // ------------------------------------------------------------------ helpers

    private static Readiness_Assessment__c toSnapshot(Result r, Datetime now) {
        Map<String, Object> explanation = new Map<String, Object>{
            'version' => r.version,
            'role' => r.role,
            'roleSource' => r.roleSource,
            'coverage' => r.coverage,
            'dimensions' => r.dimensions,
            'inputs' => r.inputs,
            'gaps' => r.gaps,
            'roles' => r.roles
        };
        return new Readiness_Assessment__c(
            Student_Profile__c = r.studentId,
            Readiness_Score__c = r.score,
            Readiness_Band__c = r.band,
            Target_Role__c = r.role,
            Coding_Score__c = r.dimensions.get('coding'),
            SQL_Score__c = r.dimensions.get('sql'),
            Aptitude_Score__c = r.dimensions.get('aptitude'),
            Core_CS_Score__c = r.dimensions.get('corecs'),
            Communication_Score__c = r.dimensions.get('communication'),
            Profile_Score__c = r.dimensions.get('profile'),
            Coverage__c = r.coverage,
            Scoring_Version__c = r.version,
            Assessed_On__c = now,
            Explanation__c = JSON.serialize(explanation, true)
        );
    }

    private static Decimal average(List<Decimal> values) {
        if (values == null || values.isEmpty()) {
            return null;
        }
        Decimal total = 0;
        for (Decimal v : values) {
            total += v;
        }
        return total / values.size();
    }

    private static Decimal round(Decimal value) {
        return value == null ? null : value.setScale(1, RoundingMode.HALF_UP);
    }
}
