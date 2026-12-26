# Normalize wayland-scanner private-code and wl-scan constants to the same
# records. Compare actual wire types, including null slots in wl_message.types.
function notice(line) {
    gsub(/[[:space:]]+/, " ", line)
    sub(/^ /, "", line)
    sub(/ $/, "", line)
    if (line != "") copyright = copyright " " line
}

# wayland-scanner output
/^#include/ { after_header=1 }
!after_header && /^ \* / { notice(substr($0,4)) }
/^static const struct wl_interface \*/ { types=1; next }
/^};/ { types=0; prefix="" }
types {
    name=$1
    sub(/^&/, "", name)
    sub(/_interface,$/, "", name)
    refs[n++]=(name=="NULL," ? "" : name)
}
/^WL_PRIVATE const struct wl_interface / {
    getline
    gsub(/[",]/, "")
    print "interface",$1,$2
}
/^static const struct wl_message / {
    prefix=$5; sub(/s\[\]$/, "", prefix); op=0
}
prefix && /{ "/ {
    split($0,a,"\"")
    sig=a[4]; gsub(/[0-9?]/,"",sig)
    target=""
    for (i=0; i<length(sig); i++)
        target=target (i ? "," : "") refs[$6+i]
    print "message",prefix "_" a[2],op++,a[4],target
}

# Blood output
/^namespace / { after_header=1 }
!after_header && NR>1 && /^\/\// { notice(substr($0,4)) }
/^pub const .*_enum_.*_entry_/ { next }
/^pub const .*_version:/ {
    sub(/_version:$/, "", $3); sub(/u32$/, "", $6)
    print "interface",$3,$6
}
/^pub const .*_opcode:/ {
    key=$3; sub(/_opcode:$/, "", key); op=$6; sub(/u32$/, "", op)
}
/^pub const .*_signature:/ { split($0,a,"\""); signature=a[2] }
/^pub const .*_interfaces:/ {
    split($0,a,"\"")
    print "message",key,op,signature,a[2]
}
END { if (copyright != "") print "notice" copyright }
