/**
 * Go Au Pair - 360 InstantDocs. Background job that saves Salesforce's 720x480 preview of each Host Family photo as a
 * temporary file on the HF App (the same preview Conga used). Runs in the background because a Lightning page's
 * session cannot read photo previews; a background job can (tested 2 Dec 2026). Handles THUMB_CHUNK photos per job
 * and chains itself for the rest. Each thumbnail's Description = '<runKey>:<original ContentVersion Id (15)>'.
 */
public with sharing class GAP_ThumbJob implements Queueable, Database.AllowsCallouts {

    private final Id hfappId;
    private final List<String> versionIds;
    private final Integer offset;
    private final String runKey;

    public GAP_ThumbJob(Id hfappId, List<String> versionIds, Integer offset, String runKey) {
        this.hfappId = hfappId;
        this.versionIds = versionIds;
        this.offset = offset;
        this.runKey = runKey;
    }

    public void execute(QueueableContext ctx) {
        Integer last = Math.min(offset + GAP_InstantDocsService.THUMB_CHUNK, versionIds.size());
        List<String> chunk = new List<String>();
        for (Integer i = offset; i < last; i++) {
            chunk.add(versionIds[i]);
        }
        GAP_InstantDocsService.saveThumbnails(hfappId, chunk, runKey);
        if (last < versionIds.size() && !Test.isRunningTest()) {
            System.enqueueJob(new GAP_ThumbJob(hfappId, versionIds, last, runKey));
        }
    }
}