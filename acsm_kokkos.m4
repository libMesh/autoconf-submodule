dnl -------------------------------------------------------------
dnl Kokkos -- optional, enables the native Kokkos FE math path
dnl -------------------------------------------------------------
AC_DEFUN([ACSM_CONFIGURE_KOKKOS],
[
  dnl For ACSM_RPATHFLAG
  AC_REQUIRE([ACSM_SET_CXX_FLAGS])

  dnl The device compilers need the standard that ACSM_CXX_COMPILER_STANDARD
  dnl detects.  AC_REQUIRE would expand that macro with its default arguments,
  dnl before the caller's own call, so check the order instead.
  m4_provide_if([ACSM_CXX_COMPILER_STANDARD], [],
                [m4_fatal([ACSM_CONFIGURE_KOKKOS must follow ACSM_CXX_COMPILER_STANDARD])])

  AC_ARG_VAR([KOKKOS_CXXFLAGS], [Extra C++ flags for compiling Kokkos sources])

  AC_ARG_WITH([kokkos],
    AS_HELP_STRING([--with-kokkos=DIR],
                   [Enable Kokkos support using the installation at DIR]),
    [KOKKOS_DIR="$withval"],
    [KOKKOS_DIR="no"])

   AC_ARG_WITH([kokkos-include],
    AS_HELP_STRING([--with-kokkos-include=DIR],
                   [Enable Kokkos support using the headers in DIR]),
    [KOKKOS_INCLUDE_DIR="$withval"],
    [KOKKOS_INCLUDE_DIR="$KOKKOS_DIR/include"])

   AC_ARG_WITH([kokkos-lib],
    AS_HELP_STRING([--with-kokkos-lib=DIR],
                   [Enable Kokkos support using the libraries in DIR]),
    [KOKKOS_LIB_DIR="$withval"],
    [KOKKOS_LIB_DIR="$KOKKOS_DIR/lib"])

  AC_ARG_WITH([kokkos-backend],
    AS_HELP_STRING([--with-kokkos-backend=BACKEND],
                   [cuda|hip|sycl|openmp|serial (default: auto-detect from KokkosCore_config.h)]),
    [KOKKOS_BACKEND="$withval"], [KOKKOS_BACKEND="auto"])

  dnl Setting --enable-kokkos-required causes an error to be emitted during
  dnl configure if Kokkos is not successfully detected.
  AC_ARG_ENABLE(kokkos-required,
                AS_HELP_STRING([--enable-kokkos-required],
                               [Error if Kokkos is not detected by configure]),
                [AS_CASE("${enableval}",
                         [yes], [kokkosrequired=yes],
                         [no],  [kokkosrequired=no],
                         [AC_MSG_ERROR(bad value ${enableval} for --enable-kokkos-required)])],
                     [kokkosrequired=no])

  dnl Allow the caller (e.g. MOOSE's configure_libmesh.sh) to pre-set the
  dnl Kokkos compiler and flags via environment variables.  If KOKKOS_CXX is
  dnl already set, we skip auto-detection entirely — the caller knows best.
  dnl We use AC_SUBST (not AC_ARG_VAR) so these flags stay scoped to .K
  dnl compilation rules and don't leak into the main CPPFLAGS/CXXFLAGS.

  AS_IF([test "x$KOKKOS_INCLUDE_DIR" != "xno/include" -a "x$KOKKOS_LIB_DIR" != "xno/lib"],
    [
      dnl Set defaults for any variables not provided by caller or auto-detect
      KOKKOS_INCLUDES="-I$KOKKOS_INCLUDE_DIR"
      KOKKOS_CPPFLAGS="${KOKKOS_CPPFLAGS:--DACSM_KOKKOS_COMPILATION}"
      KOKKOS_LDFLAGS="${KOKKOS_LDFLAGS:--L$KOKKOS_LIB_DIR ${ACSM_RPATHFLAG}${KOKKOS_LIB_DIR}}"
      KOKKOS_LIBS="${KOKKOS_LIBS:--lkokkoscore}"

      dnl KOKKOS_LDFLAGS and KOKKOS_LIBS must work with the host compiler,
      dnl which links applications.  KOKKOS_DEVICE_LDFLAGS holds flags that
      dnl only KOKKOS_CXX accepts, for links that KOKKOS_CXX drives.

      AC_CHECK_FILE([$KOKKOS_INCLUDE_DIR/Kokkos_Core.hpp],
        [
          enablekokkos=yes

          dnl CXX may carry -std switches, from the user, AC_PROG_CXX,
          dnl or ACSM_CXX_COMPILER_STANDARD.  nvcc parses the words
          dnl after -ccbin itself and rejects -std=gnu++ values, and
          dnl hipcc and icpx do not see CXX at all.  Give nvcc the host
          dnl compiler without those switches, and give every device
          dnl compiler the detected standard.  Query the MPI wrapper
          dnl through the same command, so the -std switches do not
          dnl reach its reported flags either.
          acsm_kokkos_host_cxx=""
          for acsm_word in $CXX; do
            AS_CASE([$acsm_word],
                    [-std=*], [],
                    [acsm_kokkos_host_cxx="${acsm_kokkos_host_cxx:+$acsm_kokkos_host_cxx }$acsm_word"])
          done
          acsm_kokkos_std_flag="-std=c++$acsm_cxx_version"

          dnl Only auto-detect if KOKKOS_CXX was not pre-set by the caller
          AS_IF([test "x$KOKKOS_CXX" = "x"],
            [
              KOKKOS_CFG="$KOKKOS_INCLUDE_DIR/KokkosCore_config.h"

              dnl Auto-detect backend
              AC_PROG_GREP
              AC_PROG_SED

              dnl Check if Kokkos was built with OpenMP
              have_kokkos_openmp=no
              AS_IF([test -r "$KOKKOS_CFG"],
                [AS_IF([grep -F -q '#define KOKKOS_ENABLE_OPENMP' "$KOKKOS_CFG"],
                  [have_kokkos_openmp=yes],
                  [have_kokkos_openmp=no])])

              AS_IF([test "x$KOKKOS_BACKEND" = "xauto"],
                [
                  AS_IF([test -r "$KOKKOS_CFG"],
                    [
                      AS_IF([grep -F -q '#define KOKKOS_ENABLE_CUDA' "$KOKKOS_CFG"],
                        [KOKKOS_BACKEND=cuda],
                        [AS_IF([grep -F -q '#define KOKKOS_ENABLE_HIP' "$KOKKOS_CFG"],
                          [KOKKOS_BACKEND=hip],
                          [AS_IF([grep -F -q '#define KOKKOS_ENABLE_SYCL' "$KOKKOS_CFG"],
                            [KOKKOS_BACKEND=sycl],
                            [AS_IF([test "x$have_kokkos_openmp" = "xyes"],
                              [KOKKOS_BACKEND=openmp],
                              [KOKKOS_BACKEND=serial])])])])
                    ],
                    [KOKKOS_BACKEND=serial])
                ])

              AC_MSG_RESULT([Kokkos backend: $KOKKOS_BACKEND])

              case "$KOKKOS_BACKEND" in
                cuda)
                  AC_PATH_PROG([NVCC],[nvcc],[no],[$PATH])
                  AS_IF([test "x$NVCC" = "xno"],
                    [AC_MSG_ERROR([nvcc not found but Kokkos CUDA backend requested])])
                  KOKKOS_CXX="$NVCC"

                  dnl -ccbin takes one word, and nvcc forwards later words to
                  dnl the host compiler only if they begin with '-'.  A wrapper
                  dnl such as "ccache g++", or a flag with a separate argument,
                  dnl would reach nvcc as an input file.
                  acsm_kokkos_ccbin_tail=no
                  for acsm_word in $acsm_kokkos_host_cxx; do
                    AS_IF([test "x$acsm_kokkos_ccbin_tail" = "xyes"],
                          [AS_CASE([$acsm_word],
                                   [-*], [],
                                   [AC_MSG_ERROR([nvcc cannot use CXX="$CXX" as its host compiler, because "$acsm_word" does not begin with '-'; set KOKKOS_CXX and KOKKOS_CXXFLAGS])])])
                    acsm_kokkos_ccbin_tail=yes
                  done

                  KOKKOS_DEVICE_LDFLAGS="--forward-unknown-to-host-compiler $KOKKOS_DEVICE_LDFLAGS"
                  KOKKOS_CXXFLAGS="--forward-unknown-to-host-compiler -x cu --extended-lambda --expt-relaxed-constexpr -ccbin $acsm_kokkos_host_cxx $acsm_kokkos_std_flag $KOKKOS_CXXFLAGS"

                  dnl
                  dnl credit to ChatGPT for the ensuing parsing of arch's from kokkos config
                  dnl

                  dnl harvest defined arch macros from Kokkos config
                  AC_MSG_NOTICE([Parsing Kokkos defined architectures])
                  ax_kokkos_arch_lines=`$GREP '^[[[:space:]]]*#define[[:space:]]\{1,\}KOKKOS_ARCH_[A-Za-z0-9_][A-Za-z0-9_]*' "$KOKKOS_CFG" \
                    | $SED -n 's/.*KOKKOS_ARCH_\([[A-Za-z0-9_]][[A-Za-z0-9_]]*\).*/\1/p'`
                  AC_MSG_RESULT([$ax_kokkos_arch_lines])

                  dnl Prefer numbered macros; if both generic and numbered exist, numbered will appear too.
                  ax_cuda_sms=
                  for t in $ax_kokkos_arch_lines; do
                    case "$t" in
                      KEPLER30|KEPLER)  ax_cuda_sms="$ax_cuda_sms 30" ;;
                      KEPLER32)         ax_cuda_sms="$ax_cuda_sms 32" ;;
                      KEPLER35)         ax_cuda_sms="$ax_cuda_sms 35" ;;
                      KEPLER37)         ax_cuda_sms="$ax_cuda_sms 37" ;;
                      MAXWELL|MAXWELL50) ax_cuda_sms="$ax_cuda_sms 50" ;;
                      MAXWELL52)        ax_cuda_sms="$ax_cuda_sms 52" ;;
                      MAXWELL53)        ax_cuda_sms="$ax_cuda_sms 53" ;;
                      PASCAL|PASCAL60)  ax_cuda_sms="$ax_cuda_sms 60" ;;
                      PASCAL61)         ax_cuda_sms="$ax_cuda_sms 61" ;;
                      VOLTA|VOLTA70)    ax_cuda_sms="$ax_cuda_sms 70" ;;
                      VOLTA72)          ax_cuda_sms="$ax_cuda_sms 72" ;;
                      TURING75)         ax_cuda_sms="$ax_cuda_sms 75" ;;
                      AMPERE|AMPERE80)  ax_cuda_sms="$ax_cuda_sms 80" ;;
                      AMPERE86)         ax_cuda_sms="$ax_cuda_sms 86" ;;
                      ADA89)            ax_cuda_sms="$ax_cuda_sms 89" ;;
                      HOPPER|HOPPER90)  ax_cuda_sms="$ax_cuda_sms 90" ;;
                      BLACKWELL|BLACKWELL100)  ax_cuda_sms="$ax_cuda_sms 100" ;;
                      AMD_GFX*)         ;; dnl handled below in HIP section
                      *)                AC_MSG_WARN([Unknown Kokkos Arch: $t]);;
                    esac
                  done

                  dnl Unique & sorted
                  ax_cuda_sms=`printf "%s\n" $ax_cuda_sms | awk '!seen[$0]++'`

                  dnl Emit nvcc -gencode flags (compute+code pairs)
                  if test "x$ax_cuda_sms" != x; then
                    for sm in $ax_cuda_sms; do
                      KOKKOS_CXXFLAGS="-gencode=arch=compute_${sm},code=sm_${sm} $KOKKOS_CXXFLAGS"
                    done
                  fi

                  ;;
                hip)
                  AC_PATH_PROG([HIPCC],[hipcc],[no],[$PATH])
                  AS_IF([test "x$HIPCC" = "xno"],
                    [AC_MSG_ERROR([hipcc not found but Kokkos HIP backend requested])])
                  KOKKOS_CXX="$HIPCC"
                  KOKKOS_CXXFLAGS="$acsm_kokkos_std_flag $KOKKOS_CXXFLAGS"
                  ;;
                sycl)
                  AC_PATH_PROG([ICPX],[icpx],[no],[$PATH])
                  AS_IF([test "x$ICPX" = "xno"],
                    [AC_MSG_ERROR([icpx not found but Kokkos SYCL backend requested])])
                  KOKKOS_CXX="$ICPX"
                  KOKKOS_CXXFLAGS="-fsycl $acsm_kokkos_std_flag"
                  KOKKOS_DEVICE_LDFLAGS="-fsycl $KOKKOS_DEVICE_LDFLAGS"
                  ;;
                openmp)
                  KOKKOS_CXX="${CXX}"
                  KOKKOS_CXXFLAGS="-x c++ $KOKKOS_CXXFLAGS"
                  ;;
                serial|*)
                  KOKKOS_CXX="${CXX}"
                  KOKKOS_CXXFLAGS="-x c++"
                  ;;
              esac
            ],
            [AC_MSG_RESULT([Using caller-provided KOKKOS_CXX=$KOKKOS_CXX])])

          dnl If we're using OpenMP, we probably want to add
          dnl OpenMP flags if we can.  Some compilers don't accept the
          dnl common flag, so we test first.
          AS_IF([test "x$have_kokkos_openmp" = "xyes"],
            [
              AC_MSG_CHECKING([whether the Kokkos compiler supports -fopenmp])

              acsm_save_CXX="$CXX"
              acsm_save_CXXFLAGS="$CXXFLAGS"

              CXX="$KOKKOS_CXX"
              CXXFLAGS="$CXXFLAGS $KOKKOS_CXXFLAGS -fopenmp"
              AC_LANG_PUSH([C++])

              AC_COMPILE_IFELSE([AC_LANG_PROGRAM([@%:@include <vector>],
                [
                  std::vector<int> v;
                  v.push_back(1);
                ])],
                [
                  KOKKOS_CXXFLAGS="$KOKKOS_CXXFLAGS -fopenmp"
                  KOKKOS_LDFLAGS="$KOKKOS_LDFLAGS -fopenmp"
                  AC_MSG_RESULT([yes])
                ],
                [ AC_MSG_RESULT([no]) ]
               )
              CXXFLAGS="$acsm_save_CXXFLAGS"
              CXX="$acsm_save_CXX"
              AC_LANG_POP([C++])
            ])

          dnl If KOKKOS_CXX differs from the main compiler, it may not be the MPI
          dnl wrapper and thus may need the wrapper's compile flags explicitly in
          dnl order to find mpi.h.  Query the primary CXX wrapper for compile-time
	  dnl flags and fall back to MPI_INCLUDES and MPI_LDFLAGS when probing
	  dnl is unavailable.
          KOKKOS_MPI_CPPFLAGS=""
          KOKKOS_MPI_LDFLAGS=""
          AS_IF([test "x$enablempi" = "xyes" && test "x$KOKKOS_CXX" != "x$CXX"],
            [
              AC_MSG_CHECKING([for MPI compile flags to use with KOKKOS_CXX])

              dnl Check for flags from OpenMPI mpicxx
              KOKKOS_MPI_CPPFLAGS=`$acsm_kokkos_host_cxx -showme:compile 2>/dev/null`
              KOKKOS_MPI_LDFLAGS=`$acsm_kokkos_host_cxx -showme:link 2>/dev/null`

              dnl If we found no OpenMPI results, try MPICH arguments
              AS_IF([test "x$KOKKOS_MPI_CPPFLAGS" = "x"],
                [KOKKOS_MPI_CPPFLAGS=`$acsm_kokkos_host_cxx -cxx='' -compile_info 2>/dev/null`
                 KOKKOS_MPI_LDFLAGS=`$acsm_kokkos_host_cxx -cxx='' -link_info 2>/dev/null`
                ])

	      dnl If we still have nothing, try Intel MPI arguments.  The docs
	      dnl say that these "learn how the underlying compiler is invoked,
	      dnl without actually running it", so we shouldn't need to
	      dnl actually create test.c etc.
              AS_IF([test "x$KOKKOS_MPI_CPPFLAGS" = "x"],
                [KOKKOS_MPI_CPPFLAGS=`$acsm_kokkos_host_cxx -show -c test.c 2>/dev/null | sed 's/^[^ ]* //'`
                 KOKKOS_MPI_LDFLAGS=`$acsm_kokkos_host_cxx -show -o a.out test.o 2>/dev/null | sed 's/^[^ ]* //'`
                ])

              dnl Our MPI compiler might be reporting a mix of flags
              dnl we do and do not want.  We could try to retain
              dnl everything that looks like a linker flag or include
              dnl path, but linker flags can get weird, so instead we
              dnl strip out everything that looks like a conflict.

              STRIPPED_FLAGS=""
              for flag in $KOKKOS_MPI_CPPFLAGS; do
                case "$flag" in
                  -O*) # Skip possibly-undesired optimization level
                    ;;
                  -std=*) # Skip possibly-incompatible standard
                    ;;
                  *) # Append everything else
                    STRIPPED_FLAGS="$STRIPPED_FLAGS $flag"
                    ;;
                esac
              done
              KOKKOS_MPI_CPPFLAGS=$STRIPPED_FLAGS

              dnl If we still have nothing, fall back to the env?
              AS_IF([test "x$KOKKOS_MPI_CPPFLAGS" = "x"],
                [KOKKOS_MPI_CPPFLAGS="$MPI_INCLUDES"])

              AS_IF([test "x$KOKKOS_MPI_LDFLAGS" = "x"],
                [KOKKOS_MPI_LDFLAGS="$MPI_LDFLAGS"])

              dnl Report what we finally do or do not have
              AS_IF([test "x$KOKKOS_MPI_CPPFLAGS" = "x"],
                [AC_MSG_RESULT([none found])],
                [AC_MSG_RESULT([$KOKKOS_MPI_CPPFLAGS])])

              AC_MSG_CHECKING([for MPI link flags to use with KOKKOS_CXX])
              AS_IF([test "x$KOKKOS_MPI_LDFLAGS" = "x"],
                [AC_MSG_RESULT([not found])],
                [AC_MSG_RESULT([$KOKKOS_MPI_LDFLAGS])])
            ])

          dnl Fail configure early if the chosen Kokkos compiler/flags/libs cannot
          dnl actually compile and link a minimal Kokkos program.
          AC_MSG_CHECKING([whether the Kokkos compiler configuration works])
          acsm_save_CXX="$CXX"
          acsm_save_CPPFLAGS="$CPPFLAGS"
          acsm_save_CXXFLAGS="$CXXFLAGS"
          acsm_save_LDFLAGS="$LDFLAGS"
          acsm_save_LIBS="$LIBS"

          CXX="$KOKKOS_CXX"
          CPPFLAGS="$CPPFLAGS $KOKKOS_CPPFLAGS $KOKKOS_MPI_CPPFLAGS $KOKKOS_INCLUDES"
          CXXFLAGS="$CXXFLAGS $KOKKOS_CXXFLAGS"
          LDFLAGS="$LDFLAGS $KOKKOS_DEVICE_LDFLAGS $KOKKOS_LDFLAGS $KOKKOS_MPI_LDFLAGS"
          LIBS="$LIBS $KOKKOS_LIBS"
          AC_LANG_PUSH([C++])

          AS_IF([test "x$enablempi" = "xyes"],
            [
              LDFLAGS="$LDFLAGS $MPI_LDFLAGS"
              LIBS="$LIBS $MPI_LIBS"
              AC_LINK_IFELSE(
                [AC_LANG_SOURCE([[
  #include <mpi.h>
  #include <Kokkos_Core.hpp>
  int main(int argc, char ** argv)
  {
    MPI_Init(&argc, &argv);
    Kokkos::initialize(argc, argv);
    Kokkos::finalize();
    MPI_Finalize();
    return 0;
  }
  ]])],
                [kokkos_config_works=yes],
                [kokkos_config_works=no])
            ],
            [
              AC_LINK_IFELSE(
                [AC_LANG_SOURCE([[
  #include <Kokkos_Core.hpp>
  int main(int argc, char ** argv)
  {
    Kokkos::initialize(argc, argv);
    Kokkos::finalize();
    return 0;
  }
  ]])],
                [kokkos_config_works=yes],
                [kokkos_config_works=no])
            ])
          AC_LANG_POP([C++])

          CXX="$acsm_save_CXX"
          CPPFLAGS="$acsm_save_CPPFLAGS"
          CXXFLAGS="$acsm_save_CXXFLAGS"
          LDFLAGS="$acsm_save_LDFLAGS"
          LIBS="$acsm_save_LIBS"

          AS_IF([test "x$kokkos_config_works" = "xyes"],
            [AC_MSG_RESULT([yes])],
            [AC_MSG_RESULT([no])
             AC_MSG_ERROR([Kokkos compiler/flags failed to compile and link a minimal test program])])

          AC_DEFINE([HAVE_KOKKOS], [1],
                    [Define if Kokkos support is enabled in libMesh])
          AC_MSG_RESULT(<<< Configuring library with Kokkos support >>>)
        ],
        [
          AC_MSG_WARN([Kokkos not found at $KOKKOS_INCLUDE_DIR -- disabling Kokkos FE support])
          enablekokkos=no
        ])
    ],
    [AC_MSG_NOTICE(<<< Configuring library without Kokkos support >>>)
     enablekokkos=no])

  dnl If Kokkos is not enabled, but it *was* required, error out now
  dnl instead of compiling in an invalid configuration.
  AS_IF([test "$enablekokkos" = "no" && test "$kokkosrequired" = "yes"],
        dnl We return error code 4 here, since 0 means success and 1 is
        dnl indistinguishable from other errors.
        [AC_MSG_ERROR([*** Kokkos was not found, but --enable-kokkos-required was specified.], 4)])

  AC_SUBST([KOKKOS_BACKEND])
  AC_SUBST([KOKKOS_CXX])
  AC_SUBST([KOKKOS_INCLUDES])
  AC_SUBST([KOKKOS_CPPFLAGS])
  AC_SUBST([KOKKOS_CXXFLAGS])
  AC_SUBST([KOKKOS_LDFLAGS])
  AC_SUBST([KOKKOS_LIBS])
  AC_SUBST([KOKKOS_DEVICE_LDFLAGS])
  AC_SUBST([KOKKOS_MPI_CPPFLAGS])
  AC_SUBST([KOKKOS_MPI_LDFLAGS])
  AM_CONDITIONAL(ACSM_ENABLE_KOKKOS, test x$enablekokkos = xyes)
])

