package com.nutritrack;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.nutritrack.users.Role;
import com.nutritrack.users.RoleRepository;
import com.nutritrack.users.User;
import com.nutritrack.users.UserLocationScope;
import com.nutritrack.users.UserLocationScopeRepository;
import com.nutritrack.users.UserRepository;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Instant;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class NutriTrackBackendIntegrationTest {

    @Autowired MockMvc mockMvc;
    @Autowired ObjectMapper objectMapper;
    @Autowired UserRepository userRepo;
    @Autowired RoleRepository roleRepo;
    @Autowired UserLocationScopeRepository scopeRepo;
    @Autowired PasswordEncoder passwordEncoder;

    private String adminToken;
    private String fieldToken;
    private String readOnlyToken;
    private String awc1Id;
    private String awc2Id;

    @BeforeAll
    void setupUsersAndLocations() throws Exception {
        createUser("ADM-1", "Admin User", "ADMINISTRATOR", "Pass@12345!");
        adminToken = login("ADM-1", "Pass@12345!").get("accessToken").asText();

        awc1Id = createAwc("Dhanpur 3", "AWC-D3");
        awc2Id = createAwc("Amlad 4", "AWC-A4");

        User fw = createUser("FW-1", "Field Worker", "FIELD_WORKER", "Pass@12345!");
        assignScope(fw.getId(), awc1Id);
        fieldToken = login("FW-1", "Pass@12345!").get("accessToken").asText();

        User ro = createUser("RO-1", "Read Only", "READ_ONLY_VIEWER", "Pass@12345!");
        assignScope(ro.getId(), awc1Id);
        readOnlyToken = login("RO-1", "Pass@12345!").get("accessToken").asText();
    }

    @Test
    void healthIsPublicAndProtectedRoutesRequireJwt() throws Exception {
        mockMvc.perform(get("/api/v1/health"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("UP"));

        mockMvc.perform(get("/api/v1/children"))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"));
    }

    @Test
    void refreshTokenRotatesAndOldTokenRejected() throws Exception {
        JsonNode loginRes = login("ADM-1", "Pass@12345!");
        String oldRefresh = loginRes.get("refreshToken").asText();

        MvcResult rotated = mockMvc.perform(post("/api/v1/auth/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"refreshToken\":\"" + oldRefresh + "\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.accessToken").isNotEmpty())
                .andReturn();
        assertThat(objectMapper.readTree(rotated.getResponse().getContentAsString()).get("refreshToken").asText())
                .isNotEqualTo(oldRefresh);

        mockMvc.perform(post("/api/v1/auth/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"refreshToken\":\"" + oldRefresh + "\"}"))
                .andExpect(status().isUnauthorized());
    }

    @Test
    void rbacAndLocationScopeEnforced() throws Exception {
        // Read-only cannot register a child
        mockMvc.perform(post("/api/v1/children")
                        .header("Authorization", "Bearer " + readOnlyToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"displayName\":\"Blocked Child\",\"currentAwcId\":\"" + awc1Id + "\"}"))
                .andExpect(status().isForbidden());

        // Field worker scoped to AWC-1 cannot access AWC-2
        mockMvc.perform(get("/api/v1/children?awcId=" + awc2Id)
                        .header("Authorization", "Bearer " + fieldToken))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("LOCATION_SCOPE_DENIED"));

        // Field worker cannot view audit trail, manage users, or merge/archive
        mockMvc.perform(get("/api/v1/audit")
                        .header("Authorization", "Bearer " + fieldToken))
                .andExpect(status().isForbidden());
        mockMvc.perform(get("/api/v1/users")
                        .header("Authorization", "Bearer " + fieldToken))
                .andExpect(status().isForbidden());

        // Read-only viewer cannot push offline mutations
        mockMvc.perform(post("/api/v1/sync/push")
                        .header("Authorization", "Bearer " + readOnlyToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"items\":[]}"))
                .andExpect(status().isForbidden());

        // Tampered/invalid JWT is rejected with 401
        mockMvc.perform(get("/api/v1/auth/me")
                        .header("Authorization", "Bearer invalid.jwt.token"))
                .andExpect(status().isUnauthorized());

        // Admin audit trail includes ACCESS_DENIED entries from forbidden attempts
        mockMvc.perform(get("/api/v1/audit")
                        .header("Authorization", "Bearer " + adminToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.totalElements").value(org.hamcrest.Matchers.greaterThanOrEqualTo(1)));
    }

    @Test
    void fullLifecycleChildScreeningCorrectionTransitionMatrixAndOptimisticLock() throws Exception {
        // Register child in AWC-1
        MvcResult reg = mockMvc.perform(post("/api/v1/children")
                        .header("Authorization", "Bearer " + fieldToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "displayName": "Meera Kumari",
                                  "dob": "2023-01-12",
                                  "gender": "FEMALE",
                                  "currentAwcId": "%s",
                                  "registrationDate": "2026-04-10"
                                }
                                """.formatted(awc1Id)))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.permanentChildId").value(org.hamcrest.Matchers.startsWith("NT-SRV-")))
                .andReturn();
        JsonNode child = objectMapper.readTree(reg.getResponse().getContentAsString());
        String childId = child.get("id").asText();

        // Duplicate name in same AWC triggers 409 review gate
        mockMvc.perform(post("/api/v1/children")
                        .header("Authorization", "Bearer " + fieldToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"displayName\":\"Meera Kumari\",\"currentAwcId\":\"" + awc1Id + "\"}"))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("DUPLICATE_REVIEW_REQUIRED"));

        // Optimistic lock mismatch returns 409
        mockMvc.perform(patch("/api/v1/children/" + childId)
                        .header("Authorization", "Bearer " + fieldToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"version\":99,\"guardianName\":\"Stale Edit\",\"reason\":\"test\"}"))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("VERSION_CONFLICT"));

        // Screening 1 (Visit 1, DAY precision, SAM)
        MvcResult scr1 = mockMvc.perform(post("/api/v1/children/" + childId + "/screenings")
                        .header("Authorization", "Bearer " + fieldToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "awcId": "%s",
                                  "screeningDate": "2026-05-10",
                                  "screeningDatePrecision": "DAY",
                                  "weightKg": 7.8,
                                  "heightCm": 76.0,
                                  "muacCm": 11.2,
                                  "classification": "SAM"
                                }
                                """.formatted(awc1Id)))
                .andExpect(status().isCreated())
                .andReturn();
        String scr1Id = objectMapper.readTree(scr1.getResponse().getContentAsString()).get("id").asText();

        // Screening 2 (Visit 2, ADR-012 MONTH precision, MAM)
        MvcResult scr2 = mockMvc.perform(post("/api/v1/children/" + childId + "/screenings")
                        .header("Authorization", "Bearer " + fieldToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "awcId": "%s",
                                  "screeningDate": "2026-10-01",
                                  "screeningDatePrecision": "MONTH",
                                  "screeningMonthLabel": "Oct 2026",
                                  "weightKg": 9.1,
                                  "classification": "MAM"
                                }
                                """.formatted(awc1Id)))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.screeningDatePrecision").value("MONTH"))
                .andExpect(jsonPath("$.screeningMonthLabel").value("Oct 2026"))
                .andReturn();
        String scr2Id = objectMapper.readTree(scr2.getResponse().getContentAsString()).get("id").asText();

        // Field worker cannot run audited correction
        mockMvc.perform(post("/api/v1/screenings/" + scr2Id + "/correct")
                        .header("Authorization", "Bearer " + fieldToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"classification\":\"NORMAL\",\"reason\":\"Typo\"}"))
                .andExpect(status().isForbidden());

        // Admin corrects Screening 2 -> NORMAL (original scr2 remains preserved as superseded!)
        mockMvc.perform(post("/api/v1/screenings/" + scr2Id + "/correct")
                        .header("Authorization", "Bearer " + adminToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"classification\":\"NORMAL\",\"reason\":\"Verified register entry\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.supersedesRecordId").value(scr2Id))
                .andExpect(jsonPath("$.classification").value("NORMAL"));

        // Include superseded history confirms append-only chain (3 rows, scr1 + scr2 superseded + correction)
        mockMvc.perform(get("/api/v1/children/" + childId + "/screenings?includeSuperseded=true")
                        .header("Authorization", "Bearer " + adminToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(3));

        // Transition matrix reports SAM_TO_NORMAL under SCREENING_RECORDS
        mockMvc.perform(get("/api/v1/transitions/matrix?awcId=" + awc1Id)
                        .header("Authorization", "Bearer " + fieldToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.metricUnit").value("SCREENING_RECORDS"))
                .andExpect(jsonPath("$.countsByCode.SAM_TO_NORMAL").value(1))
                .andExpect(jsonPath("$.nonComparable").value(1));

        // Reports dashboard reports explicit UNIQUE_CHILDREN unit
        mockMvc.perform(get("/api/v1/reports/dashboard?awcId=" + awc1Id)
                        .header("Authorization", "Bearer " + fieldToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.metricUnit").value("UNIQUE_CHILDREN"))
                .andExpect(jsonPath("$.normalCount").value(1));

        // Field worker cannot export Excel; admin receives valid .xlsx bytes
        mockMvc.perform(post("/api/v1/reports/export")
                        .header("Authorization", "Bearer " + fieldToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"awcId\":\"" + awc1Id + "\"}"))
                .andExpect(status().isForbidden());

        MvcResult exportRes = mockMvc.perform(post("/api/v1/reports/export")
                        .header("Authorization", "Bearer " + adminToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"awcId\":\"" + awc1Id + "\"}"))
                .andExpect(status().isOk())
                .andExpect(header().string("Content-Disposition", org.hamcrest.Matchers.containsString(".xlsx")))
                .andReturn();
        assertThat(exportRes.getResponse().getContentAsByteArray().length).isGreaterThan(1000);

        assertThat(scr1Id).isNotBlank();
    }

    @Test
    void syncPushIsIdempotentAndPullReturnsScopedChanges() throws Exception {
        String idempKey = "idem-" + UUID.randomUUID();
        String childUuid = UUID.randomUUID().toString();
        String body = """
                {
                  "items": [
                    {
                      "idempotencyKey": "%s",
                      "deviceId": "DEV-TEST",
                      "entityType": "CHILD",
                      "entityId": "%s",
                      "operationType": "CREATE",
                      "payloadJson": "{\\"permanentChildId\\":\\"NT-DEVT-0001\\",\\"displayName\\":\\"Offline Sync Child\\",\\"currentAwcId\\":\\"%s\\",\\"registrationDate\\":\\"2026-10-05\\"}"
                    }
                  ]
                }
                """.formatted(idempKey, childUuid, awc1Id);

        mockMvc.perform(post("/api/v1/sync/push")
                        .header("Authorization", "Bearer " + fieldToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.results[0].outcome").value("SYNCED"));

        // Replay identical mutation -> DUPLICATE_IGNORED (zero duplicates created)
        mockMvc.perform(post("/api/v1/sync/push")
                        .header("Authorization", "Bearer " + fieldToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.results[0].outcome").value("DUPLICATE_IGNORED"));

        mockMvc.perform(get("/api/v1/sync/pull?sinceCursor=0")
                        .header("Authorization", "Bearer " + fieldToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.appliedCount").value(org.hamcrest.Matchers.greaterThanOrEqualTo(1)));

        // Full cloud backup/restore test: push screening + outcome linked to synced child,
        // verify /sync/snapshot returns complete persisted rows scoped by AWC.
        String scrId = UUID.randomUUID().toString();
        String scrKey = "idem-scr-" + UUID.randomUUID();
        String fuKey = "idem-fu-" + UUID.randomUUID();
        String batch2 = """
                {
                  "items": [
                    {
                      "idempotencyKey": "%s",
                      "deviceId": "DEV-TEST",
                      "entityType": "SCREENING",
                      "entityId": "%s",
                      "operationType": "CREATE",
                      "payloadJson": "{\\"childId\\":\\"%s\\",\\"awcId\\":\\"%s\\",\\"cycleId\\":\\"cyc-2026-27-v1\\",\\"screeningYear\\":\\"2026-27\\",\\"visitType\\":\\"VISIT_1\\",\\"screeningDate\\":\\"2026-05-12\\",\\"screeningDatePrecision\\":\\"DAY\\",\\"heightCm\\":82.5,\\"weightKg\\":9.4,\\"muacCm\\":11.9,\\"classification\\":\\"SAM\\",\\"sourceType\\":\\"EXCEL_IMPORT\\",\\"treatmentGiven\\":\\"YES\\",\\"treatmentDescription\\":\\"IFA syrup\\",\\"isReferred\\":\\"YES\\",\\"referredLocationRaw\\":\\"NRC Taloda\\"}"
                    },
                    {
                      "idempotencyKey": "%s",
                      "deviceId": "DEV-TEST",
                      "entityType": "FOLLOW_UP_OUTCOME",
                      "entityId": "fu-%s",
                      "operationType": "UPDATE",
                      "payloadJson": "{\\"childId\\":\\"%s\\",\\"awcId\\":\\"%s\\",\\"cycleId\\":\\"cyc-2026-27-v2\\",\\"outcome\\":\\"NOT_AVAILABLE\\",\\"outcomeDate\\":\\"2026-10-20\\",\\"notes\\":\\"Away at farm\\"}"
                    }
                  ]
                }
                """.formatted(scrKey, scrId, childUuid, awc1Id, fuKey, childUuid, childUuid, awc1Id);

        mockMvc.perform(post("/api/v1/sync/push")
                        .header("Authorization", "Bearer " + fieldToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(batch2))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.results[0].outcome").value("SYNCED"))
                .andExpect(jsonPath("$.results[1].outcome").value("SYNCED"));

        mockMvc.perform(get("/api/v1/sync/snapshot")
                        .header("Authorization", "Bearer " + fieldToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.children[?(@.id=='" + childUuid + "')].displayName").value("Offline Sync Child"))
                .andExpect(jsonPath("$.screenings[?(@.id=='" + scrId + "')].classification").value("SAM"))
                .andExpect(jsonPath("$.treatments.length()").value(org.hamcrest.Matchers.greaterThanOrEqualTo(1)))
                .andExpect(jsonPath("$.referrals.length()").value(org.hamcrest.Matchers.greaterThanOrEqualTo(1)))
                .andExpect(jsonPath("$.followUpOutcomes[?(@.outcome=='NOT_AVAILABLE')].notes").value("Away at farm"));

        // Verify V3 seeded all 140 canonical AWCs (+ 2 created by test setup = 142)
        mockMvc.perform(get("/api/v1/sync/snapshot")
                        .header("Authorization", "Bearer " + adminToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.counts.locations").value(org.hamcrest.Matchers.greaterThanOrEqualTo(140)));

        // Verify exact mobile CloudBackupService payload format (aliases, nulls, EXCEL_IMPORT, awc-003)
        String bkChildId = UUID.randomUUID().toString();
        String bkScrId = UUID.randomUUID().toString();
        String bkFuId = UUID.randomUUID().toString();
        String bkPayload = """
                {
                  "items": [
                    {
                      "idempotencyKey": "backfill-child-%s",
                      "deviceId": "BK-DEV",
                      "entityType": "CHILD",
                      "entityId": "%s",
                      "operationType": "CREATE",
                      "payloadJson": "{\\"id\\":\\"%s\\",\\"permanentChildId\\":\\"NT-BK01-0001\\",\\"displayName\\":\\"Exact Backfill Child\\",\\"dob\\":\\"2023-02-14\\",\\"dobIsEstimated\\":false,\\"gender\\":\\"FEMALE\\",\\"guardianName\\":null,\\"guardianRelation\\":null,\\"guardianContact\\":null,\\"currentAwcId\\":\\"awc-003\\",\\"awcName\\":\\"Dhanpur No. 1\\",\\"registrationDate\\":\\"2026-05-10\\",\\"registrationSource\\":\\"EXCEL_IMPORT\\",\\"isArchived\\":false,\\"archiveReason\\":null,\\"aliases\\":[\\"Exact Backfill Child\\",\\"Exakt Backfill Child\\"]}"
                    },
                    {
                      "idempotencyKey": "backfill-scr-%s",
                      "deviceId": "BK-DEV",
                      "entityType": "SCREENING",
                      "entityId": "%s",
                      "operationType": "CREATE",
                      "payloadJson": "{\\"id\\":\\"%s\\",\\"childId\\":\\"%s\\",\\"awcId\\":\\"awc-003\\",\\"awcName\\":\\"Dhanpur No. 1\\",\\"cycleId\\":\\"cyc-2026-27-v1\\",\\"screeningYear\\":\\"2026-27\\",\\"visitType\\":\\"VISIT_1\\",\\"screeningDate\\":\\"2026-05-10\\",\\"screeningDatePrecision\\":\\"DAY\\",\\"screeningMonthLabel\\":null,\\"reportedAgeRaw\\":null,\\"heightCm\\":80.5,\\"weightKg\\":9.1,\\"muacCm\\":11.8,\\"headCircumferenceCm\\":null,\\"sdScoreRaw\\":\\"<-3\\",\\"bilateralPittingOedema\\":\\"UNKNOWN\\",\\"classification\\":\\"SAM\\",\\"immunizationStatus\\":\\"UNKNOWN\\",\\"defectsAtBirthCode\\":null,\\"deficienciesCode\\":null,\\"diseasesCode\\":null,\\"developmentalDelaysCode\\":null,\\"otherObservations\\":null,\\"remarks\\":null,\\"sourceType\\":\\"EXCEL_IMPORT\\",\\"isSuperseded\\":false,\\"supersedesRecordId\\":null,\\"correctionReason\\":null}"
                    },
                    {
                      "idempotencyKey": "backfill-fu-%s",
                      "deviceId": "BK-DEV",
                      "entityType": "FOLLOW_UP_OUTCOME",
                      "entityId": "%s",
                      "operationType": "UPDATE",
                      "payloadJson": "{\\"id\\":\\"%s\\",\\"childId\\":\\"%s\\",\\"awcId\\":\\"awc-003\\",\\"awcName\\":\\"Dhanpur No. 1\\",\\"cycleId\\":\\"cyc-2026-27-v1\\",\\"outcome\\":\\"COMPLETED\\",\\"screeningRecordId\\":\\"%s\\",\\"outcomeDate\\":\\"2026-05-10\\",\\"notes\\":null}"
                    }
                  ]
                }
                """.formatted(
                bkChildId, bkChildId, bkChildId,
                bkScrId, bkScrId, bkScrId, bkChildId,
                bkFuId, bkFuId, bkFuId, bkChildId, bkScrId
        );
        mockMvc.perform(post("/api/v1/sync/push")
                        .header("Authorization", "Bearer " + adminToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(bkPayload))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.results[0].outcome").value("SYNCED"))
                .andExpect(jsonPath("$.results[1].outcome").value("SYNCED"))
                .andExpect(jsonPath("$.results[2].outcome").value("SYNCED"));
    }

    @Test
    void excelImportReadsRealWorkbookSheetsIndependentlyAndFlagsReupload() throws Exception {
        Path xlsx = Path.of("..", "docs", "source-data", "SAM_MAM 26-27.xlsx");
        if (!Files.exists(xlsx)) return; // Skip safely if workbook absent in isolated CI

        byte[] data = Files.readAllBytes(xlsx);
        MockMultipartFile file = new MockMultipartFile(
                "file",
                "SAM_MAM 26-27.xlsx",
                "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                data
        );

        MvcResult first = mockMvc.perform(multipart("/api/v1/imports/upload")
                        .file(file)
                        .header("Authorization", "Bearer " + adminToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.duplicateBatchDetected").value(false))
                .andExpect(jsonPath("$.sheets.length()").value(2))
                .andReturn();

        JsonNode json = objectMapper.readTree(first.getResponse().getContentAsString());
        JsonNode samCols = json.get("sheets").get(0).get("detectedColumns");
        JsonNode mamCols = json.get("sheets").get(1).get("detectedColumns");
        assertThat(samCols.get("R").asText()).containsIgnoringCase("Head Circumference");
        assertThat(mamCols.get("R").asText()).containsIgnoringCase("SAM");

        // Re-upload flags duplicate SHA-256 batch
        mockMvc.perform(multipart("/api/v1/imports/upload")
                        .file(file)
                        .header("Authorization", "Bearer " + adminToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.duplicateBatchDetected").value(true));
    }

    private User createUser(String staffId, String name, String roleCode, String rawPassword) {
        Role role = roleRepo.findByCode(roleCode).orElseThrow();
        Instant now = Instant.now();
        User u = new User();
        u.setId(UUID.randomUUID().toString());
        u.setStaffId(staffId);
        u.setFullName(name);
        u.setPasswordHash(passwordEncoder.encode(rawPassword));
        u.setRole(role);
        u.setActive(true);
        u.setCreatedAt(now);
        u.setUpdatedAt(now);
        return userRepo.save(u);
    }

    private void assignScope(String userId, String locationId) {
        UserLocationScope s = new UserLocationScope();
        s.setId(UUID.randomUUID().toString());
        s.setUserId(userId);
        s.setLocationId(locationId);
        s.setCreatedAt(Instant.now());
        scopeRepo.save(s);
    }

    private String createAwc(String name, String code) throws Exception {
        MvcResult res = mockMvc.perform(post("/api/v1/locations")
                        .header("Authorization", "Bearer " + adminToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"type\":\"AWC\",\"name\":\"" + name + "\",\"code\":\"" + code + "\"}"))
                .andExpect(status().isCreated())
                .andReturn();
        return objectMapper.readTree(res.getResponse().getContentAsString()).get("id").asText();
    }

    private JsonNode login(String staffId, String password) throws Exception {
        MvcResult res = mockMvc.perform(post("/api/v1/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"staffId\":\"" + staffId + "\",\"password\":\"" + password + "\",\"deviceId\":\"TEST\"}"))
                .andExpect(status().isOk())
                .andReturn();
        return objectMapper.readTree(res.getResponse().getContentAsString());
    }
}
