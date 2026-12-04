# Merge UT2004-style ini overrides into a base ini.
#
#   awk -f merge-ini.awk overrides.ini base.ini > merged.ini
#
# Every key present in an override section replaces *all* occurrences of that
# key in the same base section (so repeated keys like ServerPackages= can be
# overridden as a list). Section and key names match case-insensitively, as in
# the engine. Override sections missing from the base are appended.

function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
function norm(s) { return tolower(trim(s)) }
function isHeader(s) { return s ~ /^[ \t]*\[.*\][ \t]*$/ }
function keyOf(s) { return norm(substr(s, 1, index(s, "=") - 1)) }

function flush(sec,   i) {
  if (sec in count && !(sec in done)) {
    for (i = 1; i <= count[sec]; i++) print line[sec, i]
    done[sec] = 1
  }
}

{ sub(/\r$/, "") }

FILENAME == ARGV[1] {
  if (isHeader($0)) {
    cur = norm($0)
    if (!(cur in count)) { count[cur] = 0; order[++sections] = cur; header[cur] = trim($0) }
  } else if (cur != "" && index($0, "=") > 0) {
    drop[cur, keyOf($0)] = 1
    line[cur, ++count[cur]] = $0
  }
  next
}

isHeader($0) { flush(sec); sec = norm($0); print; next }

sec != "" && index($0, "=") > 0 && ((sec, keyOf($0)) in drop) { next }

{ print }

END {
  flush(sec)
  for (i = 1; i <= sections; i++) {
    s = order[i]
    if (s in done) continue
    print ""
    print header[s]
    for (j = 1; j <= count[s]; j++) print line[s, j]
  }
}
