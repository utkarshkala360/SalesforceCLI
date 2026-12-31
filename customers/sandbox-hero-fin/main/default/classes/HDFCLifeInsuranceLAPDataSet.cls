/**
 * X360ID data sets for the LAP insurance InstantDocs templates (base object Insurance__c).
 *
 * Each insurer template has its own provider (inner class implementing WrapperProvider), registered in
 * PROVIDERS under an insurer key. Providers share only the null-safe helpers at the bottom of this class,
 * so a change for one insurer cannot alter another insurer's data. To add an insurer:
 *   1. add a key constant,  2. add a provider class,  3. register it in PROVIDERS,
 *   4. route its template to getWrapperJson(<key>, recordId) in the InstantDocs controllers.
 * A provider emits only the keys its Word template uses; everything reachable as a native merge field
 * stays a native tag.
 *
 * Every Insurance__c template needs a route here, even one with no X360ID tags: the controllers' default
 * wrapper reads the record as an Opportunity and throws for an Insurance Id.
 *
 * Insurers
 *   HDFC_LIFE_LAP      "HDFC Life Insurance Doc LAP"           {#X360ID.coBorrowers}{name},  {/X360ID.coBorrowers}
 *   ICICI_LOMBARD_LAP  "ICICI Lombard Home Protect LAP"        no X360ID tags (all native) -> empty wrapper
 *   ICICI_PRU_LAP      "ICICI Pru Super Protect Credit LAP"    no X360ID tags (all native) -> empty wrapper
 *   KOTAK_LIFE_LAP     "Kotak Life Insurance LAP"              no X360ID tags (all native) -> empty wrapper
 */
public with sharing class HDFCLifeInsuranceLAPDataSet {

    public static final String HDFC_LIFE_LAP     = 'HDFC_LIFE_LAP';
    public static final String ICICI_LOMBARD_LAP = 'ICICI_LOMBARD_LAP';
    public static final String ICICI_PRU_LAP     = 'ICICI_PRU_LAP';
    public static final String KOTAK_LIFE_LAP    = 'KOTAK_LIFE_LAP';

    public class UnknownInsurerException extends Exception {}

    /** Builds the X360ID wrapper (keys prefixed 'X360ID.') for each Insurance Id. Must be bulk-safe. */
    public interface WrapperProvider {
        Map<Id, Map<String, Object>> build(Set<Id> insuranceIds);
    }

    @TestVisible
    private static final Map<String, WrapperProvider> PROVIDERS = new Map<String, WrapperProvider>{
        HDFC_LIFE_LAP     => new HdfcLifeLapProvider(),
        ICICI_LOMBARD_LAP => new NativeOnlyProvider(),   // own instance per insurer: swap for a dedicated provider
        ICICI_PRU_LAP     => new NativeOnlyProvider(),   // if that template ever needs X360ID keys
        KOTAK_LIFE_LAP    => new NativeOnlyProvider()
    };

    // ──────────────────────────────────────────────────────────────────────────
    // Public API
    // ──────────────────────────────────────────────────────────────────────────

    /** HDFC Life LAP wrapper JSON (entry point used by the InstantDocs controllers' HDFC route). */
    public static String getWrapperJson(Id insuranceId) {
        return getWrapperJson(HDFC_LIFE_LAP, insuranceId);
    }

    /** ICICI Lombard (Group Home Protect) LAP wrapper JSON. */
    public static String getIciciLombardLapWrapperJson(Id insuranceId) {
        return getWrapperJson(ICICI_LOMBARD_LAP, insuranceId);
    }

    /** ICICI Pru (Super Protect Credit, Member Consent Form) LAP wrapper JSON. */
    public static String getIciciPruLapWrapperJson(Id insuranceId) {
        return getWrapperJson(ICICI_PRU_LAP, insuranceId);
    }

    /** Kotak Life (Group Credit Term / Complete Cover membership form) LAP wrapper JSON. */
    public static String getKotakLifeLapWrapperJson(Id insuranceId) {
        return getWrapperJson(KOTAK_LIFE_LAP, insuranceId);
    }

    /** Wrapper JSON for one Insurance record and insurer key. Unknown / inaccessible Id -> the insurer's empty wrapper. */
    public static String getWrapperJson(String insurer, Id insuranceId) {
        return JSON.serialize(getWrappers(insurer, new Set<Id>{ insuranceId }).get(insuranceId));
    }

    /** Bulk: wrapper per Insurance Id (every requested non-null Id is present in the result). */
    public static Map<Id, Map<String, Object>> getWrappers(String insurer, Set<Id> insuranceIds) {
        WrapperProvider provider = String.isBlank(insurer) ? null : PROVIDERS.get(insurer);
        if (provider == null) {
            throw new UnknownInsurerException('No InstantDocs data set registered for insurer "' + insurer + '".');
        }
        Set<Id> ids = nonNullIds(insuranceIds);
        Map<Id, Map<String, Object>> built = ids.isEmpty() ? new Map<Id, Map<String, Object>>() : provider.build(ids);
        Map<Id, Map<String, Object>> result = new Map<Id, Map<String, Object>>();
        for (Id insuranceId : ids) {
            Map<String, Object> wrapper = built == null ? null : built.get(insuranceId);
            result.put(insuranceId, wrapper == null ? new Map<String, Object>() : wrapper);
        }
        return result;
    }

    // ──────────────────────────────────────────────────────────────────────────
    // HDFC Life - LAP
    // ──────────────────────────────────────────────────────────────────────────

    /**
     * Co-borrower names: Guarantor / Co-Applicant records of the Insurance record's Loan Application
     * (a child of the parent Opportunity - out of reach of a native loop).
     * Source: Conga group GuaCoApps = query CMQ-0398 "Guarantor/Co-Applicant query"
     *   SELECT Customer__r.Name FROM Guarantor_Co_Applicant__c
     *   WHERE Credit_Application__c = <Opportunity> AND RecordType.Name IN ('Guarantor', 'Co-Applicant')
     */
    @TestVisible
    private class HdfcLifeLapProvider implements WrapperProvider {
        public Map<Id, Map<String, Object>> build(Set<Id> insuranceIds) {
            Map<Id, Id> loanByInsurance = loanApplicationIds(insuranceIds);
            Map<Id, List<Guarantor_Co_Applicant__c>> partiesByLoan = queryParties(new Set<Id>(loanByInsurance.values()));
            Map<Id, Map<String, Object>> out = new Map<Id, Map<String, Object>>();
            for (Id insuranceId : insuranceIds) {
                List<Guarantor_Co_Applicant__c> parties = partiesByLoan.get(loanByInsurance.get(insuranceId));
                out.put(insuranceId, new Map<String, Object>{
                    'X360ID.coBorrowers' => buildCoBorrowers(parties)
                });
            }
            return out;
        }
    }

    @TestVisible private static final Set<String> CO_BORROWER_RECORD_TYPES = new Set<String>{ 'Guarantor', 'Co-Applicant' };

    /** Guarantor / Co-Applicant records per Loan Application (CMQ-0398 filter), oldest first. One query. */
    @TestVisible
    private static Map<Id, List<Guarantor_Co_Applicant__c>> queryParties(Set<Id> loanApplicationIds) {
        Map<Id, List<Guarantor_Co_Applicant__c>> byLoan = new Map<Id, List<Guarantor_Co_Applicant__c>>();
        Set<Id> ids = nonNullIds(loanApplicationIds);
        if (ids.isEmpty()) {
            return byLoan;
        }
        for (Guarantor_Co_Applicant__c g : [
            SELECT Credit_Application__c, Customer__r.Name
            FROM   Guarantor_Co_Applicant__c
            WHERE  Credit_Application__c IN :ids
              AND  RecordType.Name IN :CO_BORROWER_RECORD_TYPES
            WITH USER_MODE
            ORDER BY CreatedDate, Id
        ]) {
            if (!byLoan.containsKey(g.Credit_Application__c)) {
                byLoan.put(g.Credit_Application__c, new List<Guarantor_Co_Applicant__c>());
            }
            byLoan.get(g.Credit_Application__c).add(g);
        }
        return byLoan;
    }

    /** One row per party: name = Customer__r.Name (NA when blank). Null list -> no rows. */
    @TestVisible
    private static List<Object> buildCoBorrowers(List<Guarantor_Co_Applicant__c> parties) {
        List<Object> rows = new List<Object>();
        if (parties == null) {
            return rows;
        }
        for (Guarantor_Co_Applicant__c g : parties) {
            rows.add(new Map<String, Object>{ 'name' => na(g.Customer__r == null ? null : g.Customer__r.Name) });
        }
        return rows;
    }

    // ──────────────────────────────────────────────────────────────────────────
    // Native-only templates: ICICI Lombard (Group Home Protect) LAP, ICICI Pru (Super Protect Credit) LAP,
    // Kotak Life LAP
    // ──────────────────────────────────────────────────────────────────────────

    /**
     * For templates whose every value is a native merge field (Insurance__c, its parents and Nominees__r):
     * the wrapper is intentionally empty - no query, no keys. It exists so the template has a valid route
     * instead of the controllers' default Opportunity wrapper.
     */
    @TestVisible
    private class NativeOnlyProvider implements WrapperProvider {
        public Map<Id, Map<String, Object>> build(Set<Id> insuranceIds) {
            Map<Id, Map<String, Object>> out = new Map<Id, Map<String, Object>>();
            for (Id insuranceId : insuranceIds) {
                out.put(insuranceId, new Map<String, Object>());
            }
            return out;
        }
    }

    // ──────────────────────────────────────────────────────────────────────────
    // Shared helpers (null-safe, bulk)
    // ──────────────────────────────────────────────────────────────────────────

    /** Insurance Id -> Loan Application (Opportunity) Id, for records that have one. One query. */
    @TestVisible
    private static Map<Id, Id> loanApplicationIds(Set<Id> insuranceIds) {
        Map<Id, Id> result = new Map<Id, Id>();
        Set<Id> ids = nonNullIds(insuranceIds);
        if (ids.isEmpty()) {
            return result;
        }
        for (Insurance__c ins : [
            SELECT Id, Loan_Application__c FROM Insurance__c WHERE Id IN :ids WITH USER_MODE
        ]) {
            if (ins.Loan_Application__c != null) {
                result.put(ins.Id, ins.Loan_Application__c);
            }
        }
        return result;
    }

    @TestVisible
    private static Set<Id> nonNullIds(Set<Id> ids) {
        Set<Id> result = ids == null ? new Set<Id>() : new Set<Id>(ids);
        result.remove(null);
        return result;
    }

    @TestVisible
    private static String na(String value) {
        return String.isBlank(value) ? 'NA' : value;
    }
}