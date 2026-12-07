; The release's number, here and nowhere else in the code. VER_NUM is what the menu shows after FOGJAW EDITION
; (intro.asm s_edition); VER_FULL is the whole of it, with the day it was made, as the readme, the changelog and the
; builder page give it (make_web.sh puts it on the page; make_release.sh names the release by it). It is also in
; gods.nex as text (viewer.asm ver_text), so a build can be told from its file. (Two names with no part in common:
; sjasmplus takes a DEFINE's name at the start of a longer one.)
        DEFINE VER_NUM "2.1"
        DEFINE VER_FULL "v2.1-20261205"
