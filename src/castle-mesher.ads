with Interfaces;    use Interfaces;
with Castle.Maps;   use Castle.Maps;
with Castle.Chunks; use Castle.Chunks;
with Castle.Blocks;
with Castle.Edits;
with Castle.Water;
use type Castle.Edits.Rim_Access;
use type Castle.Water.View_Access;

--  Greedy mesher: turns one generated stack (8 x 8 m, full height) into
--  packed quads.  Faces between equal neighbouring faces merge into one
--  rectangle, so flat ground and walls cost a handful of quads.
--
--  Quad layout (two words, decoded in the vertex shader):
--    W0: x 0..4, y 5..9, z 10..19 (block in the stack), w-1 20..24, face 25..27,
--        28 a cell of open water (the renderer's own), 29 soft (below),
--        30 a tuft (below), 31 a dressed roof with 29 or a half block without it
--    W1: h-1 0..7, material 8..14, detached frame 15, corner occlusion 16..23, fringe 24..31
--  Corner occlusion is two bits per corner of each block face (3 open .. 0
--  boxed in), in the order (u-, v-), (u+, v-), (u+, v+), (u-, v+); faces
--  only merge with faces that share it, so it repeats block by block.
--  Faces: 0 +X, 1 -X, 2 +Y, 3 -Y, 4 +Z, 5 -Z.  w runs along the face's u
--  axis (y for X faces, x otherwise), h along v (z for side faces, y for
--  top and bottom).
--
--  Fringe (John, 2026-11-11: "it would be nice if the edges around the
--  paths and compacted areas had some charecter too it"): on a top face of
--  turf or of bare earth, which of the eight blocks round it are the other
--  kind (bits 0 .. 3 the sides -x, +x, -y, +y; 4 .. 7 the corners -x -y,
--  +x -y, +x +y, -x +y), each within a block of its height.  The renderer
--  draws grass creeping onto the earth along those sides and the turf worn
--  along them.  It is part of what faces must share to merge.
--
--  Soft quads (John, the same day: foliage "needs a bit more organic feel to
--  it"): a face of foliage (Soft, below) that lies along an edge or at a
--  corner of its clump is a quad of its own, one block, never merged, so
--  that the corners of the block grid there can be moved.  Its w and h are
--  1 and their fields, with the occlusion's and the fringe's, carry six bits
--  for each of its four corners (in the occlusion's order: W1 16..31, then
--  W1 0..7): two bits an axis, x then y then z, 0 not, 1 drawn up the axis,
--  2 down it, toward where the foliage lies about that corner (Pull, in the
--  body); all zero for a corner that stays where it is.  A corner is moved
--  if it is drawn in on two axes or three: the renderer cuts it back, so a
--  clump of leaves has its edges and corners rounded off.  Every face that
--  meets a corner carries the same bits for it, so the faces stay joined;
--  a face none of whose corners is moved (a flat side of a clump) is meshed
--  and merged like any other.
--
--  A dressed roof (John, 2026-11-12: "the roofs, are to be smoothed, but not
--  rendered smooth instantly, the builders smooth the roofs so they don't
--  step, rounded edges around the peremeter"): a block of thatch whose
--  state says it is dressed (Castle.Blocks.Dressed) is meshed as soft quads
--  are, a face of its own to each of its faces that shows, and marked with
--  bit 31 as well.  Its corners' six bits then say exactly how far each is
--  moved (Castle.Render): on the two flat axes 1 is a quarter of a block up
--  the axis and 2 a quarter down it. At a bay, 3 on the fall axis extends
--  the corner one block opposite its pull along the other horizontal axis.
--  On z, 2 is a whole block down, 3 half
--  a block down and 1 a whole block up (the underside of the lower block
--  where a roof hangs out past its gable or lies on it, and the top of the
--  gable's daub under that, which is dressed with it).  The top edge on the side its slope falls to is brought
--  down a block (half a block at the eave, and to either side of a ridge's
--  one middle block), so that the steps of a roof are one slope, and at the
--  roof's two ends that edge is drawn in a quarter.  The moves are the
--  block's own, by its state alone: nothing of them depends on what stands
--  beside it, so a roof across a stack's edge is whole.  A face of anything
--  that looks along a roof at a dressed block shows (a roof half dressed
--  has no hole where the trimmed part ends).
--
--  Tufts (John, 2026-11-11: "grass can get a slight overhaul"): a plant
--  that stands on the ground by itself (Tuft, below: tall grass, wild
--  grain, wild vegetables) is meshed a column at a time, not merged with
--  the tufts beside it: each of its four sides one quad as high as the
--  plant (w 1, h its blocks), and its top one quad, all marked with bit
--  30.  A side shows wherever no solid block stands against it, another
--  tuft included, so every tuft is whole by itself and the renderer can
--  lean it, draw its top in and make it taller or shorter than its block,
--  by where it stands (Castle.Render, "Grass").  Its faces carry no
--  occlusion.  Tufts cast no shadow, so they come last among a stack's
--  solid quads (Mesh.Cast counts the rest) and a light's depth map is
--  drawn without them.
package Castle.Mesher is

   --  Set before starting the workers. Tree size here is for drawing
   --  only. The original blocks still govern cutting, yield and saves.
   Full_Trees : Boolean := True;
   function Grow_Tree (Bx, By, Bz : Integer) return Boolean;
   --  Felling records edits to the original shape. Use that shape on
   --  every stack the tree reaches as soon as its first cut is present.

   Soft_Bit : constant Unsigned_32 := 2 ** 29;
   Tuft_Bit : constant Unsigned_32 := 2 ** 30;
   Slope_Bit : constant Unsigned_32 := 2 ** 31;

   --  A half block fills the notch between two courses running at
   --  45 degrees. W0 bits 20 and 21 locate its right angle within the
   --  open cell (east, north). Face 0 spans the diagonal, 4 caps it.
   --  Both faces are drawn only. The saved ground is unchanged.
   Half_Blocks : Boolean := True;
   --  Worked slopes carry bit 24. W1 packs four six-bit offsets
   --  biased by 32 (SW, SE, NE, NW), skipping the material byte.
   --  The mean of four block levels is a multiple of four. So the
   --  low two bits of each offset and one more from W0 20..23 give
   --  the rise of the soil above that mean, for shading the furrow.
   Grade_Bit : constant Unsigned_32 := 2 ** 24;
   function Is_Grade (W0 : Unsigned_32) return Boolean is
     ((W0 and (Soft_Bit or Slope_Bit or Grade_Bit)) = (Slope_Bit or Grade_Bit));
   function Is_Half_Block (W0 : Unsigned_32) return Boolean is
     ((W0 and (Soft_Bit or Slope_Bit or Grade_Bit)) = Slope_Bit);
   Frame_Bit : constant Unsigned_32 := 2 ** 15;  --  W1, distinguishes timber from living oak
   pragma Compile_Time_Error (Castle.Blocks.Material'Pos (Castle.Blocks.Material'Last) >= 127,
                              "reserve one material bit for frame faces and one code for the empty LOD mask");

   subtype Tuft is Castle.Blocks.Material
     with Static_Predicate =>
       Tuft in Castle.Blocks.Tall_Grass | Castle.Blocks.Wild_Grain | Castle.Blocks.Wild_Vegetables;
   --  What is meshed as tufts.

   subtype Soft is Castle.Blocks.Material
     with Static_Predicate => Soft in Castle.Blocks.Crown | Castle.Blocks.Berry_Bush | Castle.Blocks.Bare_Bush;
   --  What is meshed as soft quads (and drawn as foliage).

   Round_Boulders : Boolean := True;
   --  A boulder is meshed as soft quads too (John, 2026-11-16: "Let's
   --  smooth the boulders"), so the renderer draws its edges and corners in
   --  (Castle.Render.Boulder_Cut) and they no longer stand in steps; what
   --  it is made of is untouched.  As foliage's, but: its body is what is
   --  solid about it (grass round its foot is not); a hollow in the rock
   --  itself (a corner with rock on five sides or more and nothing else)
   --  is drawn out toward the open as an edge is drawn in, so a notch or a
   --  step is filled to a slope, and such a corner is marked in the quad's
   --  w field, unused by a soft quad (bit 20 + the corner's number); and a
   --  corner on the stack's edge is moved as well, by what the stacks on
   --  both sides can work out alike from the generator alone (the ground
   --  and the boulders as they were made), so the two agree.  A face of
   --  anything solid that looks at a block of boulder is meshed as well,
   --  though the boulder hides it while it is whole: a corner of the
   --  boulder drawn in would otherwise leave a slit where the ground under
   --  it should show (the ground's own corners stay where they are).  Set
   --  before any stack is meshed (--no-round-boulders: as it was).

   --  A dressed roof's thatch fuller, its edges ragged (John, 2026-11-17:
   --  "Make the tatched roofs thicker when smoothing, fuller and add
   --  charecter of straw to the edges of the roof").  Trimmed, the slope
   --  lay in the hollows of the roof's steps: half a block of every step was
   --  gone, and the eave's edge was half a block thick.  Now it lies over
   --  the steps' noses (a block thicker, measured upright; the same blocks),
   --  the eave's edge is a whole block and hangs out a little, and the
   --  corners along eaves and verges hang unevenly, each by its place
   --  (Castle.Render: Thatch_Rag_Drop, Thatch_Rag_Out).  Drawing only.
   --  False (--no-full-thatch): as it was drawn before 2026-11-19.  Set
   --  before anything is meshed.
   Full_Thatch : Boolean := True;
   --  Dress a stepped bay as a diagonal edge. Off keeps the steps for comparison.
   Bay_Verges : Boolean := True;
   Fitted_Rafters : Boolean := True;
   Thatch_Rag_Drop : constant := 0.4;    --  a ragged corner hangs up to this far (blocks),
   Thatch_Rag_Out  : constant := 1.6;    --  and is drawn in or out 0.2 to 0.2 + this of its quarter block
   --  And the whole of the roof's top (John, 2026-11-19, of the edges: "can
   --  you do that ragged look to the entire surface of the roof, you nailed
   --  it on the ends, exactly what I wanted"): every corner of a dressed
   --  roof's top hangs up to Thatch_Surface_Drop, each by its place, so the
   --  slope is uneven all over; the eaves and verges are as they were, to
   --  the pixel.  False (--no-ragged-roof): only the edges.  Set before
   --  anything is meshed.
   Ragged_Surface : Boolean := True;
   Thatch_Surface_Drop : constant := 0.4;   --  (blocks: 10 cm; the edges' own amount, his to tune)

   Boulder_Feet : Boolean := True;
   --  (With Round_Boulders.)  Where a boulder meets level ground its lowest
   --  corners are its feet (John, 2026-11-16: "make the base of the
   --  boulders, so they don't look like balls plopped everywhere, they need
   --  extend into the ground"): drawn out from the rock and down into the
   --  ground (Castle.Render.Foot_Out, Foot_Down), so its lowest faces spread
   --  and go under the ground instead of standing on it; marked with z code
   --  3 in the corner's six bits.  Only where all four blocks under the
   --  corner are solid (so it lands over ground at that level, never as a
   --  lip over a step), never up (the ground's corners do not move).  The
   --  same function of the generator's ground and rock on a stack's edge.
   --  --no-boulder-feet: the boulder stands on the ground, as before.

   subtype Turf is Castle.Blocks.Material with Static_Predicate => Turf in Castle.Blocks.Grass;
   subtype Bare is Castle.Blocks.Material
     with Static_Predicate => Bare in Castle.Blocks.Dirt | Castle.Blocks.Footpath;
   --  The two kinds of ground a fringe lies between.

   type Quad is record
      W0, W1 : Unsigned_32;
   end record;
   for Quad use record
      W0 at 0 range 0 .. 31;
      W1 at 4 range 0 .. 31;
   end record;

   --  Use the same contour test at full size and on each coarse tile.
   --  The open column owns the wedge. Each layer adds a diagonal side,
   --  the final layer a single triangular cap.
   generic
      with function Cell (X, Y, Z : Integer) return Castle.Blocks.Material;
      with procedure Emit_Half (X, Y, Face, Row, Corner : Natural; Kind : Castle.Blocks.Material);
   procedure Fill_Bank
     (X, Y, Base : Integer; High : in out Integer;
      Grade_At : access function (I, J, Z : Integer) return Integer := null);

   function Half_Face (X, Y, Face, Row, Corner : Natural; Kind : Castle.Blocks.Material) return Quad;

   type Quad_Array is array (Positive range <>) of aliased Quad;
   type Quad_Access is access Quad_Array;

   type Mesh is record
      Solid : Quad_Access;          --  opaque and cut-out faces, the tufts last
      Cast  : Natural := 0;         --  how many of them can cast a shadow: all but the tufts
      Water : Quad_Access;          --  blended pass
      Z_Lo  : Integer := 0;         --  block rows the stack's faces span
      Z_Hi  : Integer := 0;
   end record;

   procedure Build (W : World; CX, CY : Integer; Work : Stack_Work; M : out Mesh;
                    Rim  : Castle.Edits.Rim_Access := null;
                    View : Castle.Water.View_Access := null;
                    Frame_Only : Boolean := False);
   --  View: the live water round the stack, which wins over the generator's.
   --  Neighbour columns across the stack edge come from the column
   --  functions, so ground and water faces between stacks are culled
   --  exactly.  Features in the neighbour (a tree crossing the edge) count
   --  as air there, which only adds a few hidden faces.  Rim carries the
   --  player's edits in those neighbouring columns, which win over the
   --  generator.  Blocks below the skin (Deep) that an edit has laid open are
   --  drawn as their real rock or ore. Half blocks compare the actual
   --  rock along the rim and use all four diagonal columns for backing.

   --  Once terrain has been packed, reuse Work for the independent frame.
   procedure Add_Frame (W : World; CX, CY : Integer; Work : Stack_Work_Access; M : in out Mesh);
   procedure Free (M : in out Mesh);
   function Count (Q : Quad_Access) return Natural is (if Q = null then 0 else Q'Length);

end Castle.Mesher;
