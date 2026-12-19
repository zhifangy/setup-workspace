#!/bin/bash
set -e

# Initialize environment
source "$(cd "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/utils.sh" && init_setup
# Set environment variables
R_ROOT_PREFIX=${R_ROOT_PREFIX:-${INSTALL_ROOT}/r}
R_BUILD_DIR=${R_BUILD_DIR:-${INSTALL_ROOT}/r_build}
R_VERSION=${R_VERSION:-4.6.2}
N_CPUS=${N_CPUS:-8}
if [ "$OS_TYPE" == "rhel8" ]; then OS_IDENTIFIER=${OS_IDENTIFIER:-"rhel-8.8"}; fi

# Check if texlive is installed, print error message if not
if ! command -v tex &> /dev/null; then
    echo "ERROR: 'tex' command not found. Please ensure that TexLive is installed correctly and the PATH is set." >&2
    echo "After installing TexLive, please re-run this script." >&2
    exit 1
fi

# Cleanup old compilation directory
if [ -d "${R_BUILD_DIR}" ]; then echo "Cleanup old R compilation directory..." && rm -rf "${R_BUILD_DIR}"; fi


if [ "$OS_TYPE" == "macos" ]; then
dependencies=(
    "gcc" "pkgconf" "pcre2" "tcl-tk" "xz" "readline" "gettext" "bzip2" "zlib" "libdeflate" "openblas" "icu4c" "curl" \
    "libffi" "freetype" "fontconfig" "libxext" "libx11" "libxau" "libxcb" "libxdmcp" "libxrender" \
    "cairo" "jpeg-turbo" "libpng" "pixman" "openjdk" "texinfo" "xquartz"
)
installed_packages=$(brew list --full-name -1)

missing_packages=()
for p in "${dependencies[@]}"; do
    if ! grep -Eq "^${p}(@.*)?$" <<< "$installed_packages"; then
        missing_packages+=("$p")
    fi
done

if [ "${#missing_packages[@]}" -gt 0 ]; then
    echo "Installing missing dependencies: ${missing_packages[*]} ..."
    brew install "${missing_packages[@]}"
fi

# Homebrew locations
BREW_PREFIX=$(brew --prefix)
BREW_GCC_PREFIX=$(brew --prefix gcc)
BREW_OPENBLAS_PREFIX=$(brew --prefix openblas)
# R compilation configuration
CONFIGURE_OPTIONS="\
    --enable-R-shlib \
    --enable-memory-profiling \
    --with-blas=\"-L${BREW_OPENBLAS_PREFIX}/lib -lopenblas\" \
    --with-lapack \
    --with-aqua \
    --with-x \
    --with-tcltk=${BREW_PREFIX}/lib \
    --with-tcl-config=${BREW_PREFIX}/lib/tclConfig.sh \
    --with-tk-config=${BREW_PREFIX}/lib/tkConfig.sh \
    --with-cairo \
    --enable-java"
# R compilation environment variable
export \
    R_BATCHSAVE="--no-save --no-restore" \
    JAVA_HOME=${BREW_PREFIX}/opt/openjdk \
    CC=clang \
    OBJC=clang \
    CXX=clang++ \
    FC="${BREW_GCC_PREFIX}/bin/gfortran" \
    CFLAGS="-g -O2 -march=native -mtune=native -falign-functions=8 -I${BREW_PREFIX}/include" \
    CPPFLAGS="-I${BREW_PREFIX}/include ${CPPFLAGS}" \
    LDFLAGS="-L${BREW_PREFIX}/lib ${LDFLAGS}" \
    FFLAGS="-g -O2 -mmacosx-version-min=11.0" \
    FCFLAGS="-g -O2 -mmacosx-version-min=11.0" \
    PKG_CONFIG_PATH=${R_ROOT_PREFIX}/lib/pkgconfig:/usr/lib/pkgconfig


elif [ "$OS_TYPE" == "rhel8" ]; then
# Use compilers and libraries from the pixi systools environment
SYSTOOLS_DIR=${SYSTOOLS_DIR:-${INSTALL_ROOT}/pixi/envs/systools}
if [ ! -x "${SYSTOOLS_DIR}/bin/clang" ]; then
    echo "ERROR: systools environment not found at ${SYSTOOLS_DIR}." >&2
    exit 1
fi
# R compilation configuration
CONFIGURE_OPTIONS="\
    --build=x86_64-redhat-linux-gnu \
    --host=x86_64-redhat-linux-gnu \
    --enable-R-shlib \
    --enable-memory-profiling \
    --with-blas \
    --with-x \
    --with-tcltk \
    --with-tcl-config=\"${SYSTOOLS_DIR}/lib/tclConfig.sh\" \
    --with-tk-config=\"${SYSTOOLS_DIR}/lib/tkConfig.sh\" \
    --with-cairo \
    --enable-java"
# R compilation environment variable
export \
    R_BATCHSAVE="--no-save --no-restore" \
    CC="${SYSTOOLS_DIR}/bin/clang" \
    OBJC="${SYSTOOLS_DIR}/bin/clang" \
    CXX="${SYSTOOLS_DIR}/bin/clang++" \
    FC="${SYSTOOLS_DIR}/bin/gfortran" \
    CPPFLAGS="-I${SYSTOOLS_DIR}/include ${CPPFLAGS}" \
    LDFLAGS="-L${SYSTOOLS_DIR}/lib -Wl,-rpath,${SYSTOOLS_DIR}/lib -Wl,-rpath-link,${SYSTOOLS_DIR}/lib ${LDFLAGS}" \
    PKG_CONFIG_PATH="${SYSTOOLS_DIR}/lib/pkgconfig" \
    LD_LIBRARY_PATH="${R_ROOT_PREFIX}/lib64/R/lib"
fi

# Download R source code
mkdir -p "${R_BUILD_DIR}"
wget -q "https://cloud.r-project.org/src/base/R-4/R-${R_VERSION}.tar.gz" -P "${R_BUILD_DIR}"
tar -xzf "${R_BUILD_DIR}/R-${R_VERSION}.tar.gz" -C "${R_BUILD_DIR}"
cd "${R_BUILD_DIR}"/R-*/

# Build R from source
echo "${CONFIGURE_OPTIONS}" | xargs ./configure --prefix="${R_ROOT_PREFIX}"
make -j"${N_CPUS}"

# Install R
# remove old installation if existed
if [ -d "${R_ROOT_PREFIX}" ]; then echo "Cleanup old R installation..." && rm -rf "${R_ROOT_PREFIX}"; fi
# install to prefix directory
make install


# Post installation configuration
if [ "$OS_TYPE" == "macos" ]; then
# replace gcc to version independent path in Makeconf file
sed -i '' "s|$(brew --cellar gcc)/$(ls -1 "$(brew --cellar gcc)")|${BREW_GCC_PREFIX}|g" "${R_ROOT_PREFIX}/lib/R/etc/Makeconf"
# add additional LD_LIBRARY_PATH (for precompiled packages)
sed -i '' "/## This is DYLD_FALLBACK_LIBRARY_PATH on Darwin (macOS) and/i\\
## Additional library from homebrew\\
export R_LD_LIBRARY_PATH=\"\${R_LD_LIBRARY_PATH}:${BREW_PREFIX}/lib:${BREW_GCC_PREFIX}/lib/gcc/current\"
" "${R_ROOT_PREFIX}/lib/R/etc/ldpaths"
# symlink homebrew installed openblas dylib to R/lib (for precompiled packages)
ln -s "${BREW_OPENBLAS_PREFIX}/lib/libopenblas.dylib" "${R_ROOT_PREFIX}/lib/R/lib/libRblas.dylib"
ln -s "${BREW_OPENBLAS_PREFIX}/lib/liblapack.dylib" "${R_ROOT_PREFIX}/lib/R/lib/libRlapack.dylib"
# set default package installation preference
# echo 'options(pkgType = "mac.binary.big-sur-arm64")' > ${R_ROOT_PREFIX}/lib/R/etc/Rprofile.site


elif [ "$OS_TYPE" == "rhel8" ]; then
# Add OS identifier to the default HTTP user agent.
# set this in the system Rprofile so it works when R is run with --vanilla.
# this allows R to use Posit hosted binary packages
# see details at https://github.com/rstudio/r-builds/blob/main/builder/build.sh
cat <<EOF >> "${R_ROOT_PREFIX}/lib64/R/library/base/R/Rprofile"
## Set the default HTTP user agent
local({
    os_identifier <- if (file.exists("/etc/os-release")) {
        os <- readLines("/etc/os-release")
        id <- gsub('^ID=|"', "", grep("^ID=", os, value = TRUE))
        version <- gsub('^VERSION_ID=|"', "", grep("^VERSION_ID=", os, value = TRUE))
        sprintf("%s-%s", id, version)
    } else {
        "${OS_IDENTIFIER}"
    }
    options(HTTPUserAgent = sprintf(
        "R/%s (%s) R (%s)", getRversion(), os_identifier,
        paste(getRversion(), R.version\$platform, R.version\$arch, R.version\$os)
    ))
})
EOF
# Build the arrow package from source against the systools environment.
# set this in the site Renviron so it applies to every package installation
# Renviron only expands the ${VAR} form, so keep the unexpanded prefix only if it uses that form
renviron_pattern='^([^$]|\$\{[a-zA-Z_][a-zA-Z0-9_]*\})*$'
SYSTOOLS_DIR_RENVIRON="${SYSTOOLS_DIR}"
if [ "${INSTALL_ROOT}/pixi/envs/systools" == "${SYSTOOLS_DIR}" ] && \
    [[ "${INSTALL_ROOT_PREFIX}" != "~"* && "${INSTALL_ROOT_PREFIX}" =~ $renviron_pattern ]]; then
    SYSTOOLS_DIR_RENVIRON="${INSTALL_ROOT_PREFIX}/pixi/envs/systools"
fi
cat <<EOF > "${R_ROOT_PREFIX}/lib64/R/etc/Renviron.site"
## Apache Arrow: build libarrow from source with all optional features
## (EXTRA_CMAKE_FLAGS can be overridden in ~/.Renviron)
LIBARROW_BINARY=\${LIBARROW_BINARY:-false}
LIBARROW_MINIMAL=\${LIBARROW_MINIMAL:-false}
EXTRA_CMAKE_FLAGS="-DPKG_CONFIG_EXECUTABLE=${SYSTOOLS_DIR_RENVIRON}/bin/pkg-config.bin -DCMAKE_PREFIX_PATH=${SYSTOOLS_DIR_RENVIRON} -DCMAKE_IGNORE_PREFIX_PATH=/usr;/usr/local"
EOF
fi

# Cleanup
rm -r "${R_BUILD_DIR}"

# Add following lines into .zshrc
echo "
Add following lines to .zshrc:

# R
export R_ROOT_PREFIX=\"${INSTALL_ROOT_PREFIX}/r\"
export PATH=\"\${R_ROOT_PREFIX}/bin:\${PATH}\"
# make sure libR.so can be found
export LD_LIBRARY_PATH=\"\${R_ROOT_PREFIX}/lib64/R/lib\${LD_LIBRARY_PATH:+:\${LD_LIBRARY_PATH}}\"
"
