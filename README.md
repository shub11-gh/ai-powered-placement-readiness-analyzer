# PlaceReady: AI-Powered Student Placement Readiness Analyzer

PlaceReady measures how ready a student is for a chosen job role, shows the gaps, and turns them into a plan. It runs on Salesforce and is used by students, mentors and placement coordinators.

Final-year B.Tech CSE project, REVA University, Center for SPEC driven Software (problem statement PS_315), supported by KSCST. Guide: Prof. Nikhil S Tengli.

## What it does

| Role | Main features |
|---|---|
| Student | Online tests, readiness score, skill gaps, resume upload, 4-week action plan, AI career plan |
| Mentor | Verifies skills and achievements, reviews AI plans, sees assigned students by risk |
| Coordinator | Readiness bands, weak areas by branch, student list with filters, CSV and print export |

## How the readiness score works

1. Six areas are scored out of 100: coding, SQL, aptitude, core CS, communication and profile strength.
2. The first five use the latest test marks (70%) and mentor-verified skills (30%). If only one exists, it is used alone.
3. The areas are combined using the weights of the student's target role. Areas without evidence are left out, not counted as zero.

| Score | Band |
|---|---|
| 80 and above | Ready |
| 65 to 79 | Almost Ready |
| 45 to 64 | Developing |
| Below 45 | At Risk |

- **Provisional** replaces Ready or Almost Ready when less than 50% of the role has been assessed.
- **Not Assessed** means there is no evidence yet.
- **Foundation** is for early-year students, who get no score or band.

Role weights and band limits are custom metadata, so they can be changed without code. The AI never sets or changes a score.

## Technology

- Apex, SOQL, triggers and queued jobs
- Lightning Web Components on an Experience Cloud site
- Google Gemini API, called through a Named Credential

## Setup

You need the [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli) and a Salesforce org with Digital Experiences enabled.

1. Log in and deploy:

   ```
   sf org login web --alias PlacementOrg
   sf project deploy start --source-dir force-app --target-org PlacementOrg
   ```

2. In Setup, open the `Gemini_External_Credential` external credential and add your own Gemini API key. The key is not stored in this repository.
3. Assign the permission sets `Placement_Student`, `Placement_Mentor` and `Placement_Coordinator`. Give each login only one role.
4. Load the learning resources, tests and demo students:

   ```
   sf apex run --file scripts/apex/seedLearningResources.apex --target-org PlacementOrg
   sf apex run --file scripts/apex/seedFoundationTests-1.apex --target-org PlacementOrg
   sf apex run --file scripts/apex/seedFoundationTests-2.apex --target-org PlacementOrg
   sf apex run --file scripts/apex/seedDemoStudents.apex --target-org PlacementOrg
   ```

5. Publish the PlaceReady site from Setup > Digital Experiences.

## Tests

```
sf apex run test --test-level RunLocalTests --code-coverage --result-format human --wait 30 --target-org PlacementOrg
```

The last full run, on 27 December 2026, passed all 123 tests with 93% code coverage. Salesforce's summary shows 133 because it also counts the 10 test setup methods.

## Project structure

| Folder | Contents |
|---|---|
| `force-app/main/default/classes` | Apex services, controllers and tests |
| `force-app/main/default/lwc` | Portal pages and components |
| `force-app/main/default/objects` | Data model |
| `force-app/main/default/customMetadata` | Role weights and band limits |
| `scripts/apex` | Setup and demo data scripts |

## Data and privacy

The demo students are synthetic. The AI plan prompt leaves out the student's name and USN. Resume reading currently sends the whole PDF to the AI service, so use demo resumes only until contact details are removed first.

## Planned next

Consent withdrawal and data deletion, contact-detail removal before resume reading, timed tests with random questions, bulk student import, and a pilot study with consenting students.
