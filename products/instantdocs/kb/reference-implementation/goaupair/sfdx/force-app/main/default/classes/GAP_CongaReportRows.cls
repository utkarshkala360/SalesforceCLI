/**
 * Go Au Pair - 360 InstantDocs.
 * Runs one of the customer's existing Conga reports exactly as Conga Composer does (&reportid=[Alias]Id?fv0=value):
 * the first report filter gets the given value, the report's own other filters, sort order and column formatting
 * stay as the customer maintains them. Returns detail rows as maps keyed like the converted template tags:
 * the column label lower-cased with every run of non-alphanumerics replaced by '_' (Conga uses the label too).
 */
public with sharing class GAP_CongaReportRows {

    /** Lower-case key used by the converted templates for a Conga column/tag name. */
    public static String key(String label) {
        if (label == null) {
            return '';
        }
        String k = label.toLowerCase().replaceAll('[^a-z0-9]+', '_');
        return k.removeStart('_').removeEnd('_');
    }

    /** Report Id by API name (the Conga button used fixed Ids; API names are the same in every org). */
    public static Id reportId(String developerName) {
        List<Report> r = [SELECT Id FROM Report WHERE DeveloperName = :developerName WITH USER_MODE LIMIT 1];
        if (r.isEmpty()) {
            throw new GAP_InstantDocsService.GapDocsException('Report not found: ' + developerName);
        }
        return r[0].Id;
    }

    /**
     * @param developerName report API name
     * @param fv0           value for the report's first filter (Conga fv0); null keeps the saved value
     */
    public static List<Map<String, String>> rows(String developerName, String fv0) {
        Id rid = reportId(developerName);
        Reports.ReportMetadata md = Reports.ReportManager.describeReport(rid).getReportMetadata();
        if (fv0 != null && !md.getReportFilters().isEmpty()) {
            md.getReportFilters()[0].setValue(fv0);
        }
        Reports.ReportResults res = Reports.ReportManager.runReport(rid, md, true);
        List<String> cols = res.getReportMetadata().getDetailColumns();
        Map<String, Reports.DetailColumn> info = res.getReportExtendedMetadata().getDetailColumnInfo();
        List<String> keys = new List<String>();
        List<String> shortKeys = new List<String>();      // "Parent Account: Shipping City" -> also "shipping_city"
        for (String c : cols) {
            String lbl = info.get(c).getLabel();
            keys.add(key(lbl));
            shortKeys.add(lbl != null && lbl.contains(': ') ? key(lbl.substringAfterLast(': ')) : null);
        }
        List<Map<String, String>> out = new List<Map<String, String>>();
        // tabular: one 'T!T' bucket; summary: one bucket per grouping, kept in report order
        List<String> buckets = new List<String>();
        Map<String, Reports.ReportFact> facts = res.getFactMap();
        if (facts.containsKey('T!T') && res.getReportMetadata().getGroupingsDown().isEmpty()) {
            buckets.add('T!T');
        } else {
            collectGroupKeys(res.getGroupingsDown().getGroupings(), buckets);
        }
        for (String b : buckets) {
            Reports.ReportFact f = facts.get(b);
            if (!(f instanceof Reports.ReportFactWithDetails)) {
                continue;
            }
            for (Reports.ReportDetailRow dr : ((Reports.ReportFactWithDetails) f).getRows()) {
                Map<String, String> row = new Map<String, String>();
                List<Reports.ReportDataCell> cells = dr.getDataCells();
                for (Integer i = 0; i < cells.size() && i < keys.size(); i++) {
                    String lbl = cells[i].getLabel();
                    // the Reports API gives line breaks in text values as <br>; Conga printed real line breaks
                    String v = lbl == null || lbl == '-' ? '' : lbl.replace('<br>', '\n');
                    row.put(keys[i], v);
                    if (shortKeys[i] != null && !row.containsKey(shortKeys[i])) {
                        row.put(shortKeys[i], v);
                    }
                }
                out.add(row);
            }
        }
        return out;
    }

    private static void collectGroupKeys(List<Reports.GroupingValue> groups, List<String> buckets) {
        if (groups == null) {
            return;
        }
        for (Reports.GroupingValue g : groups) {
            if (g.getGroupings() != null && !g.getGroupings().isEmpty()) {
                collectGroupKeys(g.getGroupings(), buckets);
            } else {
                buckets.add(g.getKey() + '!T');
            }
        }
    }
}