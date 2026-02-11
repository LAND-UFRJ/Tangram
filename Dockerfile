# =============================================================================
# Dockerfile for TANGRAM-II v3.5.1
# Legacy scientific modeling environment from LAND/UFRJ
#
# Uses Ubuntu 20.04 (Focal) for broad legacy compatibility.
# Qt3 MTK GUI is disabled (--without-mtkgui) as Qt3 is unavailable
# in any modern distro. All other components are fully built.
#
# Supports X11 forwarding for the Java Swing GUI and tgif.
# =============================================================================

# ---------------------------------------------------------------------------
# Stage 1: Build
# ---------------------------------------------------------------------------
FROM ubuntu:20.04 AS builder

# Prevent interactive prompts during package installation
ENV DEBIAN_FRONTEND=noninteractive

# ---- System build dependencies ----
RUN apt-get update && apt-get install -y --no-install-recommends \
    # Core build tools
    build-essential \
    gcc \
    g++ \
    make \
    autoconf \
    automake \
    libtool \
    # Parser generators
    bison \
    flex \
    # Java (JDK 8 — best compatibility with legacy Java 1.4+ source)
    openjdk-8-jdk \
    # X11 / GUI libraries (development headers)
    libx11-dev \
    libxt-dev \
    libxaw7-dev \
    libxmu-dev \
    libxpm-dev \
    # Other required libraries
    libreadline-dev \
    libncurses5-dev \
    # Required runtime tools (also needed at configure-time checks)
    gnuplot-nox \
    tgif \
    xterm \
    # Utilities
    ca-certificates \
    pkg-config \
    # scp/ssh are checked by configure (AC_PROG_SCP / AC_PROG_SSH)
    openssh-client \
    && rm -rf /var/lib/apt/lists/*

# ---- Java environment ----
ENV JAVA_HOME=/usr/lib/jvm/java-8-openjdk-amd64
ENV PATH="${JAVA_HOME}/bin:${PATH}"
# javac defaults to ASCII; source files contain UTF-8 (Portuguese accents)
ENV JAVA_TOOL_OPTIONS="-Dfile.encoding=UTF-8"

# ---- Copy source tree ----
WORKDIR /build/tangram2
COPY . .

# ---- Build & Install (single layer for atomicity) ----
# LIBS="-ldl"          : -ldl at end of link line (libmtk.so needs dlopen etc.)
# CFLAGS -fgnu89-inline: legacy C inline semantics (avoids undefined ref errors)
# make -j1             : avoid parallel build race in grammar (bison/flex)
# sed JAVACFLAGS       : add -encoding UTF-8 for Java source files with accents
RUN set -e && \
    chmod +x autotools.sh && \
    sed -i 's/JAVACFLAGS = -classpath/JAVACFLAGS = -encoding UTF-8 -classpath/' \
        interface/Tangram2_Interface/Makefile.am && \
    bash autotools.sh && \
    ./configure \
        --prefix=/usr/local/Tangram2 \
        --without-mtkgui \
        --with-tgif-dir=/usr/bin \
        CFLAGS="-g -O2 -fgnu89-inline" \
        LIBS="-ldl" \
        2>&1 | tee /build/configure.log && \
    make -j1 2>&1 | tee /build/build.log && \
    make install DESTDIR=/staging

# ---------------------------------------------------------------------------
# Stage 2: Runtime image (smaller footprint)
# ---------------------------------------------------------------------------
FROM ubuntu:20.04

LABEL maintainer="LAND Laboratory - UFRJ <support@land.ufrj.br>"
LABEL description="TANGRAM-II v3.5.1 — Modeling Environment"
LABEL version="3.5.1"

ENV DEBIAN_FRONTEND=noninteractive

# ---- Runtime dependencies only ----
RUN apt-get update && apt-get install -y --no-install-recommends \
    # Java runtime
    openjdk-8-jre \
    # X11 runtime libraries
    libx11-6 \
    libxt6 \
    libxaw7 \
    libxmu6 \
    libxpm4 \
    # Other runtime libraries
    libreadline8 \
    libncurses6 \
    libfl2 \
    # Required tools
    gnuplot-nox \
    tgif \
    xterm \
    gv \
    # Utilities
    bash \
    vim-tiny \
    && rm -rf /var/lib/apt/lists/*

# ---- Java environment ----
ENV JAVA_HOME=/usr/lib/jvm/java-8-openjdk-amd64
ENV PATH="${JAVA_HOME}/bin:${PATH}"

# ---- Copy installed Tangram2 from builder stage ----
COPY --from=builder /staging/usr/local/Tangram2 /usr/local/Tangram2

# ---- Tangram2 environment ----
# configure.ac appends /Tangram2 to prefix, so actual install is prefix/Tangram2
ENV TANGRAM2_HOME=/usr/local/Tangram2/Tangram2
ENV PATH="${TANGRAM2_HOME}/bin:${PATH}"
ENV LD_LIBRARY_PATH="${TANGRAM2_HOME}/lib:${LD_LIBRARY_PATH}"

# ---- Create a non-root user for running the application ----
RUN useradd -m -s /bin/bash tangram && \
    chown -R tangram:tangram /usr/local/Tangram2

# ---- Set up Xdefaults for tgif ----
RUN cp /usr/local/Tangram2/Tangram2/etc/Xdefaults /home/tangram/.Xdefaults 2>/dev/null || true && \
    chown tangram:tangram /home/tangram/.Xdefaults 2>/dev/null || true

USER tangram
WORKDIR /home/tangram

# Default command — launch the Tangram2 interface
CMD ["bash"]
