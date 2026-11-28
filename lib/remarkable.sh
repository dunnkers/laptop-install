# Shared by bin/send-to-remarkable and bin/get-from-remarkable (sourced, bash): finding
# the tablet over SSH, Finder-friendly error reporting, reading the library's metadata
# and tunnelling to the tablet's web interface.
#
# The caller sets, before sourcing:
#   RM_TITLE  dialog/notification title, e.g. "Send to reMarkable"
#   RM_CMD    command name for messages, e.g. "send-to-remarkable"
#   gui       1 when run from Finder (report with notifications and alerts)
# and may define rm_cleanup_hook, run first on exit while the connection is still up.

XOCHITL=/home/root/.local/share/remarkable/xochitl
WEB_UI=10.11.99.1:80
# Shared by both commands: the last host that worked is useful to either.
CACHE_DIR=${XDG_CACHE_HOME:-$HOME/.cache}/send-to-remarkable
RM_USER=${REMARKABLE_USER:-root}
SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=5 -o ServerAliveInterval=10
          -o HostKeyAlias="${REMARKABLE_HOSTKEY_ALIAS:-remarkable-tablet}"
          -o StrictHostKeyChecking=accept-new -o CheckHostIP=no)

# Report to the terminal, or with a notification/alert when run from Finder.
notify() {
  osascript - "$*" "$RM_TITLE" >/dev/null 2>&1 <<'OSA' || true
on run argv
  display notification (item 1 of argv) with title (item 2 of argv)
end run
OSA
}
info() {
  echo "$*"
  if [[ $gui -eq 1 ]]; then notify "$*"; fi
}
die() {
  trap - ERR
  echo "$RM_CMD: $*" >&2
  if [[ $gui -eq 1 ]]; then
    osascript - "$*" "$RM_TITLE" >/dev/null 2>&1 <<'OSA' || true
on run argv
  display alert (item 2 of argv) message (item 1 of argv) as critical
end run
OSA
  fi
  exit 1
}

# Cancel (AppleScript error -128) quits quietly; any other dialog failure (e.g. macOS
# denied automation permission) is reported. Dialogs send stderr to $work/osa.err.
dialog_failed() {
  if grep -q -- '-128' "$work/osa.err" 2>/dev/null; then exit 0; fi
  die "the dialog failed: $(tail -n 1 "$work/osa.err" 2>/dev/null)"
}

# --- connect ---------------------------------------------------------------------------
# rm_connect: sets $work (temp dir, removed on exit), $host and $ctl (the ssh control
# socket that tablet() and rm_tunnel use).
rm_connect() {
  # Short path under /tmp: the ssh control socket path must stay under 104 bytes.
  work=$(mktemp -d /tmp/s2rm.XXXXXX)
  ctl="" probe_pids=()
  trap rm_cleanup EXIT

  host=""
  # Probe every candidate at once and keep the first that answers, so an address this
  # Mac cannot reach (old address, or the tablet's IPv4 on an IPv6-only iPhone hotspot,
  # which a .local name also resolves to) never costs a timeout. Each probe opens a
  # master SSH connection (ControlPersist backgrounds it), reused afterwards for every
  # command and the tunnel; ControlPersist=120 makes an orphaned master (script killed)
  # exit on its own. The probe is ssh itself: `nc` needs ~5 s to resolve a .local name.
  local hosts=() h i p running deadline errs
  while read -r h; do hosts+=("$h"); done < <(rm_candidates | awk 'NF && !seen[$0]++')
  for i in "${!hosts[@]}"; do
    ssh "${SSH_OPTS[@]}" -o ControlMaster=yes -o ControlPersist=120 -S "$work/c$i" \
      "$RM_USER@${hosts[$i]}" "test -d $XOCHITL" </dev/null >/dev/null 2>"$work/e$i" &
    probe_pids[$i]=$!
  done
  deadline=$((SECONDS + 20))   # generous: mDNS lookups alone can take 5 s on a hotspot
  while [[ -z $host && $SECONDS -lt $deadline ]]; do
    running=0
    for i in "${!hosts[@]}"; do
      p=${probe_pids[$i]}
      [[ -n $p ]] || continue
      if kill -0 "$p" 2>/dev/null; then running=1; continue; fi
      probe_pids[$i]=""
      if wait "$p" 2>/dev/null; then host=${hosts[$i]}; ctl="$work/c$i"; break; fi
    done
    [[ -n $host || $running -eq 1 ]] || break
    [[ -n $host ]] || sleep 0.1
  done
  if [[ -z $host ]]; then
    # Say why when it is not just "unreachable": a changed host key (tablet reset) or a
    # refused key looks very different from a sleeping tablet.
    errs=$(cat "$work"/e* 2>/dev/null || true)
    if grep -q "HOST IDENTIFICATION HAS CHANGED\|Host key verification failed" <<<"$errs"; then
      die "the tablet's SSH host key changed (after a reset?). If you trust it: ssh-keygen -R ${REMARKABLE_HOSTKEY_ALIAS:-remarkable-tablet}"
    elif grep -q "Permission denied" <<<"$errs"; then
      die "the tablet refused the SSH key (is your key agent unlocked, and the key in the tablet's authorized_keys?)"
    fi
    die "reMarkable not found (tried: ${hosts[*]}). Is it awake, on the same network or USB, with SSH enabled?"
  fi

  # Remember the tablet's own network addresses and the name that worked, for next time.
  local addrs
  addrs=$(tablet "ip -o addr show scope global" </dev/null 2>/dev/null |
    awk '$3 ~ /^inet6?$/ {sub(/\/.*/, "", $4); if ($4 !~ /^10\.11\.99\./) print $4}') || addrs=""
  mkdir -p "$CACHE_DIR"
  { [[ -n $addrs ]] && printf '%s\n' "$addrs"; echo "$host"; } | awk '!seen[$0]++' > "$CACHE_DIR/host"
}

rm_candidates() {
  if [[ -n ${REMARKABLE_HOST:-} ]]; then echo "$REMARKABLE_HOST"; return; fi
  [[ -s $CACHE_DIR/host ]] && cat "$CACHE_DIR/host"
  echo 10.11.99.1
  for h in ${REMARKABLE_HOSTS:-}; do echo "$h"; done
  echo imx8mm-ferrari.local
  echo remarkable.local
}

rm_cleanup() {
  local p s
  # Stop probes still connecting. `jobs -pr` lists only children bash knows are still
  # running, so a finished probe's PID (possibly reused by another process) is never
  # signalled; `wait` reaps them quietly (no "Terminated" job notice).
  for p in $(jobs -pr); do
    kill "$p" 2>/dev/null || true
    wait "$p" 2>/dev/null || true
  done
  if declare -F rm_cleanup_hook >/dev/null; then rm_cleanup_hook || true; fi
  for s in "$work"/c*; do
    [[ -S $s ]] && ssh -S "$s" -O exit tablet >/dev/null 2>&1 || true
  done
  rm -rf "$work"
}

tablet() { ssh -S "$ctl" tablet "$@"; }

# rm_tunnel: forwards a local port to the tablet's web interface; sets $web.
rm_tunnel() {
  local try p port=""
  for try in 1 2 3; do
    p=$((20000 + RANDOM % 10000))
    if ssh -S "$ctl" -O forward -L "127.0.0.1:$p:$WEB_UI" tablet >/dev/null 2>&1; then
      port=$p; break; fi
  done
  [[ -n $port ]] || die "could not open an SSH tunnel to $host"
  web=http://127.0.0.1:$port
}

# --- library metadata ------------------------------------------------------------------
# rm_read_meta OUT [folders]: every .metadata as "uuid<TAB>json" lines (folders only with
# the second argument).
rm_read_meta() {
  local only='true'
  [[ ${2:-} == folders ]] && only='grep -q CollectionType "$f"'
  tablet "cd $XOCHITL && for f in *.metadata; do $only || continue; \
    printf '%s\t' \"\${f%.metadata}\"; tr -d '\n\r' < \"\$f\"; echo; done" > "$1"
}

# JSON parsing happens in JavaScript for Automation (built into macOS; the tablet has no
# python, and /usr/bin/python3 needs the Xcode tools).
read -r -d '' RM_JXA <<'JS' || true
ObjC.import('Foundation');
function readFile(p) {
  return $.NSString.stringWithContentsOfFileEncodingError(p, $.NSUTF8StringEncoding, null).js;
}
function readMeta(text) {             // lines "uuid<TAB>metadata json" -> {uuid: meta}
  var meta = {};
  text.split('\n').forEach(function (line) {
    var i = line.indexOf('\t');
    if (i < 0) return;
    try { meta[line.slice(0, i)] = JSON.parse(line.slice(i + 1)); } catch (e) {}
  });
  return meta;
}
function paths(meta, wantType) {      // [[path, uuid, meta]] of live items of one type
  var pathOf = function (id, depth) {
    var m = meta[id];
    if (!m || depth > 50) return null;
    if (m.deleted || m.parent === 'trash') return null;
    if (!m.parent) return m.visibleName;
    var up = pathOf(m.parent, depth + 1);
    return up === null ? null : up + ' › ' + m.visibleName;
  };
  var out = [], count = {};
  Object.keys(meta).forEach(function (id) {
    if (meta[id].type !== wantType) return;
    var p = pathOf(id, 0);
    if (p !== null) { out.push([p, id, meta[id]]); count[p] = (count[p] || 0) + 1; }
  });
  // Same-named items in one place: add the uuid prefix so each label stays pickable.
  out.forEach(function (r) { if (count[r[0]] > 1) r[0] += ' [' + r[1].slice(0, 8) + ']'; });
  return out;
}
function run(argv) {
  var mode = argv[0], text = readFile(argv[1]);
  if (mode === 'folders') {           // -> "uuid<TAB>path", sorted by path
    var out = paths(readMeta(text), 'CollectionType');
    out.sort(function (a, b) { return a[0].localeCompare(b[0], undefined, { numeric: true }); });
    return out.map(function (r) { return r[1] + '\t' + r[0]; }).join('\n');
  }
  if (mode === 'documents') {         // -> "uuid<TAB>path", most recently changed first
    var docs = paths(readMeta(text), 'DocumentType');
    var t = function (m) { return Number(m.lastModified) || 0; };
    docs.sort(function (a, b) { return t(b[2]) - t(a[2]) || a[0].localeCompare(b[0]); });
    return docs.map(function (r) { return r[1] + '\t' + r[0]; }).join('\n');
  }
  if (mode === 'new-doc') {           // listings after, before [, expected name] -> new name
    var before = {};
    JSON.parse(readFile(argv[2])).forEach(function (d) { before[d.ID] = true; });
    var added = JSON.parse(text).filter(function (d) {
      return !before[d.ID] && d.Type !== 'CollectionType';
    });
    // Prefer the expected title (PDFs), compared in one Unicode form: macOS file names
    // are often decomposed (NFD), the tablet may store composed (NFC). Otherwise, e.g.
    // for EPUBs (titled by the book), take the only new document there is.
    var nfc = function (s) { return String(s || '').normalize('NFC'); };
    var want = nfc(argv[3]);
    var hit = added.filter(function (d) { return nfc(d.VisibleName) === want; });
    if (want && hit.length) return hit[0].VisibleName;
    return added.length === 1 ? added[0].VisibleName : '';
  }
  throw new Error('unknown mode ' + mode);
}
JS
jxa() { osascript -l JavaScript -e "$RM_JXA" "$@"; }

# rm_resolve TSV QUERY KIND [HINT]: sets $match to the one "uuid<TAB>path" line in TSV
# (from jxa folders or documents) matching QUERY by uuid, full path, or else by the last
# path component (without the " [uuid prefix]" added to duplicates: only that exact tag,
# so a name of its own like "Paper [2024]" stays whole). A variable, not output: die in a
# $(...) subshell would not exit.
rm_resolve() {
  # The query goes in via the environment: `awk -v` would mangle backslashes in it.
  match=$(Q=$2 awk -F'\t' 'BEGIN {q = ENVIRON["Q"]} $1 == q || $2 == q' "$1")
  if [[ -z $match ]]; then
    match=$(Q=$2 awk -F'\t' 'BEGIN {q = ENVIRON["Q"]}
      {n = split($2, p, " › "); t = " [" substr($1, 1, 8) "]"; k = length(p[n]) - length(t)
       if (k > 0 && substr(p[n], k + 1) == t) p[n] = substr(p[n], 1, k)
       if (p[n] == q) print}' "$1")
  fi
  [[ -n $match ]] || die "no $3 '$2' on the tablet${4:+ ($4)}"
  [[ $(printf '%s\n' "$match" | wc -l | tr -d ' ') -eq 1 ]] ||
    die "$3 name '$2' is ambiguous, use its full path or uuid: $(printf '%s\n' "$match" | cut -f2 | tr '\n' ';')"
}
