#!/usr/bin/env bash
# Generate an InstantDocs DOCX through InstantDocsCustomDocController (wrapper included), wait, download, convert to PDF.
# Usage: gen.sh <recordId> <templateId> <outBaseName>
set -e
REC=$1; TPL=$2; OUT=$3; TYPE=${4:-DOCX}; EXT=$(echo $TYPE | tr A-Z a-z)
SF="$APPDATA/npm/sf.cmd"; DIR="~/Downloads/Hero App Form LAP Review/generated"; mkdir -p "$DIR"
TMP=$(mktemp -d)
echo "InstantDocsCustomDocController.GenerationStart g = InstantDocsCustomDocController.generateDocument('$REC','$TPL','$TYPE'); System.debug('JOB='+g.jobId);" > "$TMP/g.apex"
START=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cmd //c "$SF" apex run -o HeroUAT2 -f "$(cygpath -w "$TMP/g.apex")" > "$TMP/run.log" 2>&1 || { cat "$TMP/run.log"; exit 1; }
grep -o "JOB=[^ ]*" "$TMP/run.log" | head -1
for i in $(seq 1 40); do
  cmd //c "$SF" data query -o HeroUAT2 -q "SELECT Name, x360dc__Status__c, x360dc__Document_Version_Id__c, x360dc__Fail_Reason__c FROM x360dc__X360_Document_Manager__c WHERE x360dc__Template__c='$TPL' AND x360dc__Parent_Record_Id__c='$REC' AND CreatedDate >= $START ORDER BY CreatedDate DESC LIMIT 1" --json > "$TMP/q.json" 2>/dev/null || true
  read NAME ST VER FR < <(python -c "import json;r=json.load(open(r'$(cygpath -w "$TMP/q.json")'))['result']['records'];r=r[0] if r else {};print(r.get('Name','-'),r.get('x360dc__Status__c','-'),r.get('x360dc__Document_Version_Id__c') or '-',(r.get('x360dc__Fail_Reason__c') or '-').replace(' ','_')[:200])")
  if [ "$VER" != "-" ]; then break; fi
  if [ "$ST" = "Failed" ] || [ "$ST" = "Error" ]; then echo "FAILED $NAME $FR"; exit 2; fi
  sleep 6
done
echo "$NAME $ST $VER"
[ "$VER" = "-" ] && { echo "timeout"; exit 3; }
cmd //c "$SF" api request rest "services/data/v62.0/sobjects/ContentVersion/$VER/VersionData" -o HeroUAT2 --stream-to-file "$(cygpath -w "$DIR/${OUT}_${NAME}.$EXT")" > /dev/null 2>&1
[ "$EXT" = "docx" ] && powershell -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$(dirname "$0")/topdf.ps1")" -Files "$(cygpath -w "$DIR/${OUT}_${NAME}.docx")" > /dev/null 2>&1
ls -la "$DIR/${OUT}_${NAME}".*
