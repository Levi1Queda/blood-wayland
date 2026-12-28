# Consume wl-scan's raw constants. Keep notices and public constants, drop
# ABI word helpers, and group messages in opcode order for --catalog.
BEGIN { requests=events=0 }
function finish() {
    if (!iface) return
    print "\npriv fn " iface "_interface() -> Interface {"
    print "    Interface { name: \"" iface "\", version: " iface "_version,"
    print "        requests: [" req "        ],"
    print "        events: [" evt "        ] }"
    print "}\n"
    req=evt=""
    requests=events=0
}
!header && /^\/\// { print; next }
/^namespace wlgen$/ { print "namespace wlnative\n"; header=1; next }
!/^pub const / { next }
{ print }
/_enum_.*_entry_/ { next }
$3 ~ /_version:$/ {
    finish()
    iface=$3
    sub(/_version:$/, "", iface)
}
$3 ~ /_opcode:$/ {
    key=$3
    sub(/_opcode:$/, "", key)
    op=$6
    sub(/u32$/, "", op)
    row="\n            Message { signature: " key "_signature, refs: " key "_interfaces, since: " key "_since, destructor: " key "_destructor },"
    if (index(key,iface "_request_")==1 && op==requests) {
        req=req row
        requests++
    } else if (index(key,iface "_event_")==1 && op==events) {
        evt=evt row
        events++
    } else {
        print "Unexpected wl-scan opcode: " $0 > "/dev/stderr"
        exit 1
    }
}
END {
    if (!header || !iface) exit 1
    finish()
}
