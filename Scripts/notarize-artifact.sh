#!/bin/zsh
set -euo pipefail
[[ $# == 3 ]] || { echo 'Usage: notarize-artifact.sh INPUT EVIDENCE KEYCHAIN_PROFILE' >&2; exit 2; }
input="$1"
evidence="$2"
profile="$3"
mkdir -p "$evidence"
submitted="$evidence/$(basename "$input")"
if [[ ! -f "$evidence/submission.json" ]]; then
  [[ ! -e "$submitted" ]] || { echo 'Existing submission must be inspected before retrying' >&2; exit 1; }
  cp -p "$input" "$submitted"
  (cd "$evidence" && shasum -a 256 "$(basename "$submitted")" > submitted.sha256)
  xcrun notarytool submit "$submitted" --keychain-profile "$profile" --output-format json > "$evidence/submission.json"
else
  cmp -s "$input" "$submitted" || { echo 'Existing submission has a different artifact identity' >&2; exit 1; }
fi
submission_id="$(plutil -extract id raw -o - "$evidence/submission.json")"
xcrun notarytool wait "$submission_id" --keychain-profile "$profile" --output-format json > "$evidence/result.json"
xcrun notarytool log "$submission_id" --keychain-profile "$profile" "$evidence/notary-log.json"
python3 - "$evidence" "$submitted" <<'PY'
from pathlib import Path
import json,sys,hashlib
p=Path(sys.argv[1]); log=json.loads((p/'notary-log.json').read_text()); result=json.loads((p/'result.json').read_text())
with Path(sys.argv[2]).open('rb') as f: uploaded=hashlib.file_digest(f,'sha256').hexdigest()
if result.get('status')!='Accepted' or log.get('status')!='Accepted' or log.get('sha256')!=uploaded or log.get('issues'):
    raise SystemExit('Apple notarization did not accept the exact submission without issues')
print('NOTARIZATION_ACCEPTED')
PY
