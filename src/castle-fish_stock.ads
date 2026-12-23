with Castle.Math; use Castle.Math;
with Castle.Poses;

--  Fish in the store: up to a dozen little silver river fish, 30 to 34 cm
--  long, every one of them drawn.  They lie on their sides on whatever is
--  there for them (a store's planks, the square): nothing is drawn under
--  them.  Eight lie flat in four rows of two, head to tail with their
--  neighbours, and four more over the gaps on top.  A fish's place goes by
--  its number, so bringing one or taking the last moves none of the others,
--  and none is left lying on one that has gone.  The same fish lie on a
--  cart's boards, up to a full load of them.
package Castle.Fish_Stock is

   Max_Fish : constant := 12;     --  in one place: any more are not drawn
   Square_M : constant := 0.86;   --  they keep inside a square of this side (metres), turned with them
   Max_Load : constant := 32;     --  on one cart (its sixteen loads of two): any more are not drawn

   procedure Put (Centre : Vec3; Turn : Float; Count : Natural);
   --  Count fish into Castle.Figures for this frame.  Centre: the middle of
   --  their place, on the surface they lie on (world metres).  Turn: the
   --  way their rows run (radians from +X toward +Y).  All of them go in,
   --  or none when the frame's figures or the looks have run out.  Main
   --  thread only.

   procedure Put_On_Cart (Ground : Vec3; Turn : Float; Count : Natural; Front_Full, Has_Pad : Boolean := False);
   --  Count fish on the boards of the cart Castle.Props.Put_Cart draws at
   --  the same Ground and Turn, clear of the places where it stacks other
   --  goods: at both ends of the bed; with Front_Full (the kit or the salt
   --  packed there) against the tail board and between the goods and the
   --  front; with Has_Pad (a crock aboard) at the front, or beside the crock
   --  if that is full too.  Given those two, a fish's place goes by its
   --  number alone: none moves as other goods come and go.  All of them or
   --  none, as Put.

   procedure Carry (Palms : Castle.Poses.Frame; Count : Natural);
   --  One or two whole fish across the hands of whoever moves them. X runs
   --  from one palm to the other. A cook's frame tips over the pot.

   type Resting is array (Positive range <>) of Castle.Poses.Frame;
   --  Fish by where they are, a frame to each: the middle of its body, its
   --  back along X, a flank up or down along Y and its nose along Z, all as
   --  long as its size against a fish of 32 cm.

   function On_Cart (Ground : Vec3; Turn : Float; Number : Positive; Front_Full, Has_Pad : Boolean := False)
     return Castle.Poses.Frame;
   --  Fish Number of a cart's load, just as Put_On_Cart draws it.

   procedure Pass (Palms : Castle.Poses.Frame; Places : Resting; Board_Z, Aboard : Float);
   --  One or two fish on their way over a cart's side board, the top of it
   --  at Board_Z.  Aboard 0: across the palms, as Carry has them.  1: lying
   --  at Places (On_Cart).  Between the two they go up out of the hands,
   --  over the board and down.  The first of Places is the one further from
   --  the hands: it goes first, and taken off again (Aboard falling) it
   --  comes last, so that neither passes over the other.  They are drawn
   --  here or with the rest of the load, never in both.

   procedure Fall (From : Resting; Centre : Vec3; Turn : Float; Count : Natural; Fallen : Float);
   --  Fish let go nose up, at From, over a place that holds Count.  Fallen
   --  0: still there.  1: lying where Put has them once they are counted.

   function Position (Centre : Vec3; Turn : Float; Number : Positive) return Vec3;
   --  The middle of fish Number's body, where Put lays it (past Max_Fish:
   --  the last one's).  With Number the count in the store it is the one to
   --  take, and the place where the next is put with one more: nothing lies
   --  on either.

end Castle.Fish_Stock;
