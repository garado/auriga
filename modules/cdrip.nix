# ▄▀█ █▄▄ █▀▀ █▀▄ █▀▀
# █▀█ █▄█ █▄▄ █▄▀ ██▄

{
  flake.modules.homeManager.cdrip =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      cfg = config.cdrip;
    in
    {
      options.cdrip.stagingPath = lib.mkOption {
        type = lib.types.str;
        description = "Directory that abcde rips into";
        example = "/mnt/vault/Music/Library/.abcde-staging";
      };

      options.cdrip.libraryPath = lib.mkOption {
        type = lib.types.str;
        description = ''
          Where tracks from finished rips are placed, as `<libraryPath>/<Artist>/<Album> (<Year>)/<tracks>`.
        '';
        example = "/mnt/vault/Music/Library";
      };

      config.home.packages = [
        pkgs.abcde
        pkgs.lame
        pkgs.flac
        pkgs.vorbis-tools

        (pkgs.writeShellScriptBin "cdrip" ''
          set -euo pipefail

          staging="${cfg.stagingPath}"
          library="${cfg.libraryPath}"

          valid_formats="vorbis ogg mp3 flac mp2 spx mpc m4a wav wv ape opus mka aiff"
          is_valid_format() {
            case " $valid_formats " in
              *" $1 "*) return 0 ;;
              *) return 1 ;;
            esac
          }

          quality=()
          disc=""
          args=()
          while [ "$#" -gt 0 ]; do
            case "$1" in
              -t|--type)
                shift
                while [ "$#" -gt 0 ] && is_valid_format "$1"; do
                  quality+=("$1")
                  shift
                done
                if [ "${"$"}{#quality[@]}" -eq 0 ]; then
                  echo "cdrip: -t needs one or more of: $valid_formats" >&2
                  exit 1
                fi
                ;;
              --disc)
                shift
                disc="${"$"}{1:-}"
                if ! [[ "$disc" =~ ^[0-9]+$ ]]; then
                  echo "cdrip: --disc needs a disc number" >&2
                  exit 1
                fi
                shift
                ;;
              *)
                args+=("$1")
                shift
                ;;
            esac
          done

          abcde_opts=()
          if [ "${"$"}{#quality[@]}" -gt 0 ]; then
            abcde_opts+=(-o "$(IFS=,; echo "${"$"}{quality[*]}")")
          fi
          # read by ~/.abcde.conf: sets the DISCNUMBER tag and the "DD-" filename prefix.
          # (abcde's own -W would renumber tracks as 101, 201, ...)
          export CDRIP_DISC="$disc"

          abcde "${"$"}{abcde_opts[@]}" "${"$"}{args[@]}"

          # print a track's ARTIST tag value(s), one per line
          track_artists() {
            local ext="${"$"}{1##*.}"
            case "${"$"}{ext,,}" in
              flac) ${pkgs.flac}/bin/metaflac --show-tag=ARTIST "$1" ;;
              ogg|vorbis) ${pkgs.vorbis-tools}/bin/vorbiscomment -l "$1" | ${pkgs.gnugrep}/bin/grep -i '^artist=' ;;
              mp3) ${pkgs.python3Packages.mutagen}/bin/mid3v2 -l "$1" | ${pkgs.gnugrep}/bin/grep '^TPE1=' ;;
            esac | ${pkgs.gnused}/bin/sed 's/^[^=]*=//' || true
          }

          # abcde joins MusicBrainz artist credits into one ARTIST string, so Navidrome
          # shows "A & B, C" as a single artist. These albums need `beet import` for ARTISTS tags.
          multi_artist_re=', | & | feat\.? | ft\.? | x | vs\.? '
          multi_artist_albums=()

          if [ -n "$(${pkgs.coreutils}/bin/ls -A "$staging" 2>/dev/null)" ]; then
            while IFS= read -r -d "" albumdir; do
              mapfile -d "" tracks < <(${pkgs.findutils}/bin/find "$albumdir" -maxdepth 1 -type f -regextype posix-extended -iregex '.*\.(vorbis|ogg|mp3|flac|mp2|spx|mpc|m4a|wav|wv|ape|opus|mka|aiff)' -print0 | ${pkgs.coreutils}/bin/sort -z)

              if [ "${"$"}{#tracks[@]}" -eq 0 ]; then
                continue
              fi

              artistdir="$(${pkgs.coreutils}/bin/dirname "$albumdir")"

              # abcde only tags mp3 compilations (as TPE2=Various); tag all formats consistently
              if [ "$(${pkgs.coreutils}/bin/basename "$artistdir")" = "Various Artists" ]; then
                for track in "${"$"}{tracks[@]}"; do
                  ext="${"$"}{track##*.}"
                  case "${"$"}{ext,,}" in
                    flac)
                      ${pkgs.flac}/bin/metaflac --remove-tag=ALBUMARTIST --remove-tag=COMPILATION \
                        --set-tag="ALBUMARTIST=Various Artists" --set-tag="COMPILATION=1" "$track"
                      ;;
                    ogg|vorbis)
                      ${pkgs.vorbis-tools}/bin/vorbiscomment -a \
                        -t "ALBUMARTIST=Various Artists" -t "COMPILATION=1" "$track"
                      ;;
                    mp3)
                      ${pkgs.python3Packages.mutagen}/bin/mid3v2 --TPE2 "Various Artists" --TCMP 1 "$track"
                      ;;
                    *)
                      echo "cdrip: can't tag $ext as a compilation, skipping $(${pkgs.coreutils}/bin/basename "$track")" >&2
                      ;;
                  esac
                done
              fi

              while IFS= read -r -d "" cover; do
                ${pkgs.coreutils}/bin/cp -n "$cover" "$albumdir"/
              done < <(${pkgs.findutils}/bin/find "$artistdir" -maxdepth 1 -type f -iname 'cover.*' -print0)

              rel="${"$"}{albumdir#"$staging"/}"
              rel="${"$"}{rel//YEAROPEN/(}"
              rel="${"$"}{rel//YEARCLOSE/)}"
              dest="$library/$rel"

              for track in "${"$"}{tracks[@]}"; do
                artists="$(track_artists "$track")"
                if ${pkgs.gnugrep}/bin/grep -qiE -- "$multi_artist_re" <<< "$artists"; then
                  multi_artist_albums+=("$dest")
                  break
                fi
              done

              ${pkgs.coreutils}/bin/mkdir -p "$dest"
              ${pkgs.rsync}/bin/rsync -a --remove-source-files "$albumdir"/ "$dest"/

              echo "Placed ${"$"}{#tracks[@]} tracks into $dest"
              for track in "${"$"}{tracks[@]}"; do
                echo "$(${pkgs.coreutils}/bin/basename "$track")"
              done
            done < <(${pkgs.findutils}/bin/find "$staging" -mindepth 2 -maxdepth 2 -type d -print0)

            if [ "${"$"}{#multi_artist_albums[@]}" -gt 0 ]; then
              echo
              echo "Some tracks credit several artists in one ARTIST tag. To split them for Navidrome, run:"
              for album in "${"$"}{multi_artist_albums[@]}"; do
                printf '  beet import %q\n' "$album"
              done
            fi

            # covers were copied into each album; drop the originals, then empty dirs
            ${pkgs.findutils}/bin/find "$staging" -mindepth 2 -maxdepth 2 -type f -iname 'cover.*' -delete
            ${pkgs.findutils}/bin/find "$staging" -mindepth 1 -depth -type d -empty -delete

            if [ -n "$(${pkgs.coreutils}/bin/ls -A "$staging" 2>/dev/null)" ]; then
              echo "cdrip: these files were not moved and are still in $staging:" >&2
              ${pkgs.findutils}/bin/find "$staging" -mindepth 1 >&2
              exit 1
            fi
          fi
        '')
      ];

      config.home.file.".abcde.conf".text = ''
        OUTPUTTYPE=flac
        OUTPUTDIR="${cfg.stagingPath}"
        WAVOUTPUTDIR="${"$"}{OUTPUTDIR}"

        # cdrip --disc N: tag DISCNUMBER and prefix filenames "NN-" (e.g. 02-01 Track.flac)
        DISCNUMBER="${"$"}{CDRIP_DISC:-}"
        DISCPREFIX=""
        if [ -n "$DISCNUMBER" ]; then
        	DISCNUMBER="$((10#$DISCNUMBER))"
        	DISCPREFIX="$(printf %02d "$DISCNUMBER")-"
        fi

        OUTPUTFORMAT='${"$"}{ARTISTFILE}/${"$"}{ALBUMFILE} YEAROPEN${"$"}{YEAR}YEARCLOSE/${"$"}{DISCPREFIX}${"$"}{TRACKNUM} ${"$"}{TRACKFILE}'
        # must stay 2 levels deep (<artist>/<album>) so cdrip picks it up
        VAOUTPUTFORMAT='Various Artists/${"$"}{ALBUMFILE} YEAROPEN${"$"}{YEAR}YEARCLOSE/${"$"}{DISCPREFIX}${"$"}{TRACKNUM} ${"$"}{ARTISTFILE} - ${"$"}{TRACKFILE}'
        PADTRACKS=y
        GETALBUMART=y
        EMBEDALBUMART=y
        CDCOVERARTIST="musicbrainz"
        MP3ENCODERSYNTAX=lame
        LAMEOPTS="-b 320"
        FLACOPTS="-f --best"

        # pass genre through as free text instead of abcde's numeric mapping
        do_getgenreid ()
        {
        	echo "''${@}"
        	return 0
        }

        # strip only filesystem-unsafe characters, keep spaces
        mungefilename ()
        {
        	echo "''${@}" | sed -e 's/^\.*//' | tr -d '/\\:*?"<>|'
        }
      '';
    };
}
