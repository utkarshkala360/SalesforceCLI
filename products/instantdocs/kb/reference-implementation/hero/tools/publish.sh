#!/usr/bin/env bash
# Publish a local .docx as the ACTIVE version of an InstantDocs template (same as the add-in's Publish), optionally
# replacing x360dc__Object_Query__c.  Backs up the current values first.
# Usage: publish.sh <templateId> <file.docx> [query.soql]
set -e
TPL=$1; DOCX=$2; QRY=$3
SF="$APPDATA/npm/sf.cmd"
HERE="$(cd "$(dirname "$0")/.." && pwd)"; LOG="$HERE/publish_log"; mkdir -p "$LOG"
STAMP=$(date -u +%Y%m%dT%H%M%SZ)
cmd //c "$SF" data query -o HeroUAT2 -q "SELECT Id, Name, x360dc__Active_Version_Id__c, x360dc__Object_Query__c, LastModifiedDate, LastModifiedBy.Name FROM x360dc__Template__c WHERE Id='$TPL'" --json > "$LOG/backup_${TPL}_$STAMP.json" 2>/dev/null
python - "$LOG/backup_${TPL}_$STAMP.json" <<'PY'
import json, sys
r = json.load(open(sys.argv[1], encoding='utf-8'))['result']['records'][0]
print('backup:', r['Name'], 'active', r['x360dc__Active_Version_Id__c'], 'modified', r['LastModifiedDate'], r['LastModifiedBy']['Name'])
PY
python - "$TPL" "$(cygpath -w "$DOCX")" "$LOG/cv_$STAMP.json" <<'PY'
import json, sys, base64
tpl, docx, out = sys.argv[1:4]
json.dump({'Title': 'UploadedFromWord', 'PathOnClient': 'WordDoc.docx', 'FirstPublishLocationId': tpl,
           'VersionData': base64.b64encode(open(docx, 'rb').read()).decode()}, open(out, 'w'))
PY
cmd //c "$SF" api request rest "services/data/v62.0/sobjects/ContentVersion" --method POST --body "@$(cygpath -w "$LOG/cv_$STAMP.json")" -o HeroUAT2 > "$LOG/cv_result_$STAMP.json" 2>/dev/null
rm -f "$LOG/cv_$STAMP.json"
CV=$(python -c "import json;print(json.load(open(r'$(cygpath -w "$LOG/cv_result_$STAMP.json")'))['id'])")
echo "new ContentVersion $CV"
python - "$CV" "$QRY" "$LOG/patch_$STAMP.json" <<'PY'
import json, sys
cv, q, out = sys.argv[1], sys.argv[2], sys.argv[3]
body = {'x360dc__Active_Version_Id__c': cv}
if q:
    body['x360dc__Object_Query__c'] = open(q, encoding='utf-8').read().strip()
json.dump(body, open(out, 'w'))
PY
cmd //c "$SF" api request rest "services/data/v62.0/sobjects/x360dc__Template__c/$TPL" --method PATCH --body "@$(cygpath -w "$LOG/patch_$STAMP.json")" -o HeroUAT2 > /dev/null 2>&1
cmd //c "$SF" data query -o HeroUAT2 -q "SELECT x360dc__Active_Version_Id__c FROM x360dc__Template__c WHERE Id='$TPL'" 2>/dev/null | grep 068
cmd //c "$SF" api request rest "services/data/v62.0/sobjects/ContentVersion/$CV/VersionData" -o HeroUAT2 --stream-to-file "$(cygpath -w "$LOG/verify_$CV.docx")" > /dev/null 2>&1
cmp "$LOG/verify_$CV.docx" "$DOCX" && echo "verified: uploaded bytes identical to $DOCX" && rm -f "$LOG/verify_$CV.docx"
echo "$STAMP $TPL $CV $(basename "$DOCX") query=${QRY:+yes}" >> "$LOG/publish_history.txt"
