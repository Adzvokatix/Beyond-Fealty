with Castle.Bodies; use Castle.Bodies;
with Castle.Deer;

--  The horse (John, 2026-11-25: "we are going to add horses, horses pulling
--  carts, and serfs leading horses pulling carts.  The game starts with two
--  horses and two carts"; his design document's start: two horses from the
--  Count, for the two carts).  Made as a deer is (Castle.Deer): boxes on the
--  5 cm pixel grid with a painted skin, hung on the same fifteen bones put to
--  a four-legged use, posed by Castle.Deer.Solve and moved by
--  Castle.Animals' stepper; its own shape and coats.  Not a class of deer:
--  that type is saved by position and indexes the meat tables.
--
--  A small cart horse of the time, some thirteen and a half hands: 1.41 m
--  at the withers, 1.55 m from its chest to its buttock, its head 0.65 m long
--  on a neck of 0.9 m (as its boxes were left after the first still: 6.5 and
--  Neck_P + 1 body pixels of 5 cm, the head's box lying across the neck's top),
--  its legs set 0.175 m out from its middle. Every horse wears a halter.
--  A cart horse also wears a collar round the foot of its neck and a band
--  behind its withers to hold the shafts while hitched.
--
--  Since 2026-11-27 (his "we need to sharpen up the horse models a little
--  bit") it is drawn sharper, by the same measures (Sharp, below), its
--  skin alike on its two sides (Even_Sides), and its legs bend fore and
--  aft wherever it stands (Legs_Fore_Aft): three switches, each of which
--  gives that part of it as it was.
package Castle.Horses is

   type Coat is (Bay, Dun, Chestnut, Grey);
   --  bay: brown, its mane, tail and lower legs black; dun: sand with a
   --  dark mane and a stripe down its back; chestnut: red-brown all over,
   --  its mane a shade paler; grey: pale grey, dappled, its mane paler still
   --  (and, the sharper horse's markings: a bay's star and one white sock,
   --  on its near hind; a dun's bars above its knees; a chestnut's blaze
   --  and two white hind socks; a grey's dapples two pixels each)

   Barrel_Round : constant := 3.0;   --  the rounding of the hindquarters and the forequarters, body pixels

   Legs_Fore_Aft : Boolean := True;
   --  A horse's legs bend fore and aft wherever it stands: its forelegs'
   --  knees forward and its hocks back, by its own heading (John,
   --  2026-11-27: "we added horses, we need to sharpen up the horse models
   --  a little bit").  As they were, every knee and hock bent toward the
   --  horse's place from the world's origin (Castle.Deer.Legs_Fore_Aft has
   --  the whole of it): where the played game's stable stands, all four the
   --  same way, as far as 2.9 body pixels to one side, the upper legs out of
   --  the body on that side.  False (the game's --no-legs-fore-aft): as
   --  they were.  Drawing only; Castle.Animals reads it for every horse.

   Sharp : Boolean := True;
   --  The sharper horse (John, 2026-11-27: "we added horses, we need to
   --  sharpen up the horse models a little bit"): the same bones, measures,
   --  harness points and colours; a body of three boxes with a belly line, a
   --  slimmer neck with a mane that stands on its crest, a head that
   --  narrows to its muzzle and is painted a voxel fine, leaves for ears,
   --  legs that lie within its sides and narrow to the knee and the fetlock,
   --  hooves that widen to the ground, a tail clear of the rump, a marking
   --  a coat (the body's Build_Sharp has each).  As tall at the withers, as
   --  long in the body, its ears no higher (deer_check).  False (the game's
   --  --no-sharp-horse): the horse as it was, to the box and the texel.
   --  Read when a coat's look is first made (Castle.Animals): an option of
   --  the start.  First values, his to judge:
   Sharp_Rump_Round   : constant := 3.8;   --  the rounding of its three body boxes, body pixels (Barrel_Round
   Sharp_Barrel_Round : constant := 4.0;   --  was the two's)
   Sharp_Chest_Round  : constant := 3.6;
   Sharp_Neck_Round   : constant := 2.2;   --  and of its neck and its cranium (the rule gave 1.2)
   Sharp_Head_Round   : constant := 2.2;
   Sharp_Fore_In      : constant := 0.35;  --  an upper leg's middle lies this far inside its joint, body pixels
   Sharp_Hind_In      : constant := 0.45;
   Sharp_Mane_Fall    : constant := 1.6;   --  the mane falls this far down each side of the neck from its crest

   Even_Sides : Boolean := True;
   --  Its skin is painted alike on its two sides (2026-11-27, of John's "we
   --  need to sharpen up the horse models a little bit": the faults in the
   --  paint, no box changed).  A side face's columns run to the viewer's
   --  right (Castle.Bodies, the net), so they run forward on its right side
   --  and backward on its left, and what was painted by a column's number
   --  lay at one place on one side and at another on the other: the mane's
   --  fall was down the front two columns of the neck on both sides, the
   --  throat (now the back two, the crest); the eye a pixel further forward
   --  on the right side than on the left; the halter's strap by the muzzle
   --  on the right side and by the poll on the left (now by the poll on
   --  both, behind the eye); the noseband a broken ring, a pixel from the
   --  muzzle's root on the right side and on top, two pixels further
   --  forward on the left side and underneath (now one ring at Halter_Y,
   --  where the lead is tied under the jaw).  False (the game's
   --  --no-even-sides): as it was.  Read when a coat's look is first made
   --  (Castle.Animals): an option of the start.
   function Dims return Castle.Deer.Dims;
   --  Its measures (Castle.Deer.Dims; Size is what Castle.Animals' gaits
   --  and filters are scaled by, an adult doe's 1).

   procedure Build (C : Coat; Winter : Boolean; R : out Rig; Skin : out Skin_Pixels;
                    Harnessed : Boolean := True);
   --  Raises Program_Error if the nets do not fit the skin (deer_check
   --  builds every coat to make sure they do).

   procedure Build_Harness (R : out Rig; Skin : out Skin_Pixels);
   --  The two pieces left off by Harnessed => False, on the same bones.

   --  Where its harness is, in the frame of the bone it is on (body
   --  pixels: X right, Y forward, Z along the bone): for whatever is drawn
   --  to it.
   Band_Y    : constant := -5.0;    --  the band round its barrel, on the forequarters (Chest)
   Band_Z    : constant := -1.0;    --  the shafts' tips are held at its sides there, this far over the
                                    --  shoulder joint
   Band_Out  : constant := 6.3;     --  and this far out from its middle (half the band's width and a little)
   Halter_Y  : constant := 7.0;     --  the lead is tied to the halter under its jaw, on the head bone
   Halter_Z  : constant := 14.0;

end Castle.Horses;
