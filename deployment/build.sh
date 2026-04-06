#!/bin/bash
##########################################################################
#
# deployment/build.sh
# Non-interactive build script for Docker containerization
#
# Bypasses the interactive license/configure prompts in first_run by
# directly calling the individual setup scripts with pre-seeded config.
#
##########################################################################

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC_DIR="$(cd "$SCRIPT_DIR/../src" && pwd)"

cd "$SRC_DIR"

echo "=== Playground Plus Docker Build ==="
echo ""

# Phase 1: Pre-seed configuration if autoconfig.h doesn't exist
if [ ! -f include/autoconfig.h ]; then
    echo "--- Pre-seeding configuration from defaults ---"

    if [ -f configure/.config.h ]; then
        echo "    Using existing configure/.config.h"
    elif [ -f configure/Configure.defaults ]; then
        echo "    Generating from Configure.defaults"
        # The .config.h is the C header version of the config.
        # Copy from defaults if we don't have a prior config.
        cp configure/Configure.defaults configure/.config.h
        # Also create the shell-format .config from defaults
        # by converting #define X Y to X=Y format
        grep "^#define" configure/Configure.defaults | \
            sed 's/#define \([A-Z_]*\) \(.*\)/\1=\2/' | \
            sed 's/#define \([A-Z_]*\)/\1=y/' > configure/.config 2>/dev/null || true
        grep "^#undef" configure/Configure.defaults | \
            sed 's/#undef \([A-Z_]*\)/# \1 is not set/' >> configure/.config 2>/dev/null || true
    else
        echo "ERROR: No configure/.config.h or Configure.defaults found"
        exit 1
    fi

    cp configure/.config.h include/autoconfig.h
    echo "    Installed include/autoconfig.h"
fi

# Phase 2: Ensure .Makefile_objects marker exists (setup checks for it)
touch .Makefile_objects

# Phase 3: Run OS detection and Makefile generation (non-interactive)
# The setup script has 'read' prompts we need to bypass
echo ""
echo "--- Running OS detection and Makefile setup ---"

PG_VERSION=$(egrep "#define PG_VERSION" include/config.h | cut -d'"' -f2)

uname_system=$(uname -s 2>/dev/null) || uname_system=unknown
uname_machine=$(uname -m 2>/dev/null) || uname_machine=unknown
uname_release=$(uname -r 2>/dev/null) || uname_release=unknown

echo "    Host system            : $uname_system"
echo "    Host machine           : $uname_machine"
echo "    Host release           : $uname_release"

# Convert slash to dash
uname_system=$(echo "$uname_system" | sed "s#/#-#g")

# Find the makefile for this OS
makefile="unknown"
case $uname_system in
    SunOS)
        release_major=$(echo "$uname_release" | cut -f 1 -d .)
        case $release_major in
            5) makefile="Solaris" ;;
            *) makefile="SunOS" ;;
        esac
        ;;
    *)
        uname_system=$(ls configure/makefiles | grep -i "^$uname_system" || true)
        if [ -f "configure/makefiles/$uname_system" ]; then
            makefile="$uname_system"
        else
            echo "ERROR: No makefile found for OS '$uname_system'"
            echo "Available: $(ls configure/makefiles/)"
            exit 1
        fi
        ;;
esac

# Header detection
echo -n "    Checking               : headers.."
flags="-DNDEBUG"
egrep -h "#include <.*\.h>" *.c | sed "s/ *#/#/g" | sort | uniq > temp.c
gcc -E temp.c 1>temp.txt 2>/dev/null || true
if [ -n "$(egrep -i 'extern * int * scandir * \(__const' temp.txt 2>/dev/null)" ]; then
    flags="$flags -DNEED_CONST_DIRENT"
fi
if [ -n "$(egrep -i 'typedef * unsigned * int * socklen_t;' temp.txt 2>/dev/null)" ]; then
    flags="$flags -DHAVE_SOCKLEN_T"
fi
if [ -n "$(egrep -i 'extern * int * sigemptyset *' temp.txt 2>/dev/null)" ]; then
    flags="$flags -DHAVE_SIGEMPTYSET"
fi
if [ -z "$(egrep -i 'extern * int * bind *' temp.txt 2>/dev/null)" ]; then
    flags="$flags -DNEED_BIND_DECL"
fi
if [ -z "$(egrep -i 'extern * int * listen *' temp.txt 2>/dev/null)" ]; then
    flags="$flags -DNEED_LISTEN_DECL"
fi
if [ -z "$(egrep -i 'extern * int * getitimer *' temp.txt 2>/dev/null)" ]; then
    flags="$flags -DNEED_GETITIMER_DECL"
fi
if [ -z "$(egrep -i 'extern * int * getrlimit *' temp.txt 2>/dev/null)" ]; then
    flags="$flags -DNEED_GETRLIMIT_DECL"
fi
if [ -z "$(egrep -i 'extern * char * \*crypt *' temp.txt 2>/dev/null)" ]; then
    flags="$flags -DNEED_CRYPT_DECL"
fi
rm -f temp.txt temp.c

echo -n " crypt.."
libs=""
cat > temp.c << 'CEOF'
#include <time.h>
void main(void)
{
  timelocal(0);
  crypt(0,0);
}
CEOF
gcc temp.c -o temp.exe 2>temp.output || true
if [ -n "$(grep 'crypt' temp.output 2>/dev/null)" ]; then
    libs="-lcrypt"
fi
if [ -n "$(grep 'timelocal' temp.output 2>/dev/null)" ]; then
    flags="$flags -DUSE_MKTIME"
fi
rm -f temp.c temp.exe temp.output
echo " ok"

# Resolve the actual makefile name (case-insensitive match)
makefile=$(ls configure/makefiles | grep -i "^$makefile\$")

if [ ! -f "configure/makefiles/$makefile" ]; then
    echo "ERROR: Unable to find makefile for OS. Aborting."
    exit 1
fi

echo "    Using details from     : makefiles/$makefile"

# Source the OS-specific makefile settings
. "configure/makefiles/$makefile"

MF_OTHER_CFLAGS="$flags"
if [ -n "$libs" ]; then
    MF_LIBS="$MF_LIBS $libs"
fi

echo "    Makefile description   : $MF_OS"
echo "    Makefile o/s defines   : $MF_OS_CFLAGS"
echo "    Makefile o/s libraries : $MF_LIBS"

# Generate the real Makefile from template
cat configure/Makefile.template | grep -v "^//" | \
    sed -e "s/\*MF_DATE\*/$MF_DATE/g" \
        -e "s/\*MF_OS\*/$MF_OS/g" \
        -e "s/\*MF_AUTHOR\*/$MF_AUTHOR/g" \
        -e "s/\*MF_OS_CFLAGS\*/$MF_OS_CFLAGS/g" \
        -e "s/\*MF_OTHER_CFLAGS\*/$MF_OTHER_CFLAGS/g" \
        -e "s/\*MF_LIBS\*/$MF_LIBS/g" \
    > Makefile

echo "    Makefile installed successfully"

# Phase 4: Generate object list and dependencies (non-interactive)
echo ""
echo "--- Generating dependencies ---"

# generate root.h first (needed by gcc -M)
bash configure/get_dir > /dev/null

# Generate .Makefile_objects
echo -e "#\n# Makefile objects created automatically\n# DO NOT EDIT\n#\n" > .Makefile_objects

echo "glue.c" > .tmp

ls *.c | grep -v -f configure/object_exclusions | while read id; do
    if [ -z "$(egrep '^(void|int) main[ ]*\(.*\)' "$id")" ]; then
        echo "$id" >> .tmp
    fi
done

sort .tmp > .tmp2
mv .tmp2 .tmp

# Find #included .c files to exclude
rm -f .tmp-called
for id in $(cat .tmp); do
    grep '#include ".*\.c"' "$id" | cut -d'"' -f2 >> .tmp-called 2>/dev/null || true
done
touch .tmp-called

cat .tmp | grep -v -f .tmp-called > .objects
rm -f .tmp .tmp-called

flag=0
cat .objects | while read id; do
    if [ "$flag" = "0" ]; then
        echo -n "OBJECTS = " >> .Makefile_objects
        flag=1
    else
        echo -n "          " >> .Makefile_objects
    fi
    echo "\$(OBJECT_LOCATION)/$(echo "$id" | cut -d"." -f1).o \\" >> .Makefile_objects
done
rm -f .objects

# Generate .depend
echo -e "#\n# Dependencies created automatically\n# DO NOT EDIT\n#\n" > .depend

rm -f .rawdep
ls *.c | while read id; do
    gcc -M "$id" >> .rawdep 2>/dev/null || true
done
sed -e '1,$s/^[a-z]/$(OBJECT_LOCATION)\/&/' .rawdep >> .depend
rm -f .rawdep

echo "    Dependencies generated"

# Phase 5: Build
echo ""
echo "--- Compiling ---"

# Ensure output directories exist
mkdir -p ../bin ../junk ../logs

make all
make setup

echo ""
echo "=== Build complete ==="
echo "Binaries installed to: $(cd ../bin && pwd)/"
ls -la ../bin/
