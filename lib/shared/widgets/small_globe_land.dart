/// The land of the small globe: longitude and latitude in tenths of a
/// degree, one list per coast, land on the right hand. Natural Earth 1:110m
/// (public domain, naturalearthdata.com), made simpler: only what can be
/// seen at about 20 points.
///
/// Packed (boss 2026-12-27, web size budget): each coast is one word, the
/// words split by a space. Each step from the last longitude or latitude is
/// one letter of [_steps] (its place minus 40), or "!" and two letters for a
/// longer step (place x 89 + place - 3600). [smallGlobeLand] unpacks it once.
const String smallGlobeLandPacked =
    r'!99!Cy!NXU!Os<!N,W!Kuq!N2Kt[!L2l!N;H!N&b!NcX!OqS!Nz=.i!N>C!N;W!Nw?!NFYT!N/'
    r'!NSr!LY!L|!M}!Lj!LD0!LeLqA!L|@!Ob#!NH]!Op[!L_b!N9^!Ox!N.!N7F!NC_mD!N>V!NMG'
    r'!N8b!M}@!O:v!N97!N?NW!L{vf!NMi!N(W_D!NXLm^p@!N>W!N2?!O1XPV]>!NML!NL<!O=1!L'
    r'h!L~j,!L_8 !au!HrYIB3&23Q !S,!KxP80!LU8;8jYpHb!N(!N* !^Y!Kv`AW#f?!My!LnM!L'
    r'w.!Lf(=@X?D/U5r?DWf;9<e/X!LsF!LU0/VTh5!N+VKEaThNFg`!MxW!M~!N+uEWgbQKW!MwEC'
    r'.!M}2e!N: !]SA[7j_!N37l7I@q-1R-g8<!LuVXXEa!L}aFGCZ_S-Z ![S[>A*MT=fU;@_+<TH'
    r'bG0CNGhYp !YC!Ll-_!L^!NUdJ!N3!LtIEi5 !Zd`XDAL<!Lw!LlXBfSgoXstg>:7 !^?!Q]F9'
    r'!Lz=FX!L~FWEF=BLEancmNW`iVbn /!T(L3!M~,J?!Le@`[:ST]_R,jY` !99!U7!N-2fSbD.<'
    r'!Ln`!vN>`6!LM5!LcM?!Lu!Lr%D!N.!NJ!N.!L{8EZ3I<6!L%L!L`!L|!N2=A!Lx!Ls!Lu3L!L'
    r'w*b!L}/AQg7YS]!L}FRb)<V;rH,9k!Lt+!Lr!LW.IB:[3:l!LzP)#.LZ!LuqD!L}t(Y!L}1]@s'
    r';ZRrA!M}IU/DNd0!M|!L{@H@!Li!L|I!Lp55#!NDD!N*8H!L~!M{!LvJ!L~SD[/J!LyqDJU6b0'
    r'UWO;dNfeQ7l:8+09!Lj0!Ls?E!Mx!LU!NfP[C:>e!M{!LWS+!N.!LiGFa@!N5^L?,!Lg!L]!Lc'
    r'B8M&Z6I!Lr!Lr(T!L|0=L351!L|1!LiD!L{!NAD!N%4va!N>;!N-.uW!Mx@_3H=b!Lh=!LaN+g'
    r'!L}!N#Cg]pDth!Mz!M~rPipnsGs[!NSRF,!NL*fg!N>:!N-S^!N(!LPM?j!N=g!M~BoSLX!Lwh'
    r'fc!L~CZA5F?VUU3R/#X>!LiE[8E;>Q7!N#!LgvH=!N/%=OE5Fb!Lf!Mz5@+M!Ls!Lg,E*WH!N1'
    r'!N?QTh+ilLJYnPplpQQrcSP(nK!N<[PdgIEd!N.U!LiK=VOgua>V!Lj,W30#/F4!Mw9A2PFp!N'
    r'+g!NK!N)!NN[k=!NP<J=!LcPt2OYfGgbaIHgjIM>!N>d!N2GT^!NC;;knbkEI!Lki^I!N%_=YX'
    r'uGCa!N3PQY!N}ZrZ!NU:!Lx=!NTB!NDR!My1WW!N@JSZ!Nr9!N0Na>!NKFV[ !R|!R-ZCA2!M|'
    r'GBlbWCXDC4niWM^%H5; !C>!U<n6`ikKY3!L{H!LR!LnH9f;!NX9f%Z[Aco`9eQq!NIAa0mcj#'
    r'!M{<^4!L|:!LgM!Lx+!N0fS/lJWXTB!Lo5EW`U!Ln=N8#E:)HaT*!Lo!L}V!Li(!N#!LtOKB!L'
    r'rP5<G*M5`.]FlUXcnR;!Lo!N+GI!L}f6`UjCagmZN,`m_=!N3NHE!N)%mKi=Z4F>cIMCUSkCPB'
    r'!M|K!M~3N*)!L~7!LN!Ld/@&!Lv!Ln5H7W_4C;!LyGO:/I^>&/_=**V<1?%]Fr]`>PYgYIRc=E'
    r'T!N0d!M~Y!Ns@f!Lzj/!N26eL[^bARNXt!N#B!M{?S@<:V0`;p(S*e:H!Lbh9^Hk!LN!NNN=!N'
    r')!La1]LZ1_VV.!Mz,^.!MzC!NPcBNX!Lvh!Ld!N=!K~j!Ly<Xc!LX!Lr!Lg=!N1h_a!LuK,`Th'
    r'tTMW!L}I.Z!N4Q!Lzj!NTg!Oe4!NH^!O-1!M|Jj[!M|AtW^@V!M| !@]!Ua!N0?K[lI!Mz2?A!'
    r'KwQAU!N#Q!LpN`U,P !Cf!Ub!MyS]<lT!NW2D?!N9;9:!L~Zo0JF&Wh;!L*i!M|VZ`!Lhk!LEO'
    r'>` !Ei!Vl!N6F!Kj.C4!L2JY[oI:j!N&O!LD[ !JI!Vp!N3E!L<F!O[F!LXBS!Ll!L}CZB4Nl='
    r'(TDA!MwL!KP!Ly!Lu!Lp*V,i5rmi&JPYlK!L{X1t!L%]!M|Q!LfS!N@[mf!OPLX]';

const String _steps =
    r'#%&()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[]^_`abcdefghijklmnopqrstuvwxyz{|}~';

/// One list per coast: longitude, latitude, longitude, latitude, ...
final List<List<int>> smallGlobeLand = [
  for (final coast in smallGlobeLandPacked.split(' ')) _unpack(coast),
];

List<int> _unpack(String coast) {
  final out = <int>[];
  final last = [0, 0];
  for (var i = 0; i < coast.length; i++) {
    final step = coast[i] == '!'
        ? _steps.indexOf(coast[++i]) * 89 + _steps.indexOf(coast[++i]) - 3600
        : _steps.indexOf(coast[i]) - 40;
    out.add(last[out.length & 1] += step);
  }
  return out;
}
