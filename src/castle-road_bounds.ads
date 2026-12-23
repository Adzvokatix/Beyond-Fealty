--  Classify the columns of one cart search from conservative boxes
--  around path strips. The exact road rule decides every candidate.
package Castle.Road_Bounds is
   type Mark is (Unchecked, On_Strip, Off_Strip, Distant);
   for Mark'Size use 8;
   type Grid is array (Integer range <>, Integer range <>) of Mark;  --  Y, X

   type Box is record
      X0, X1, Y0, Y1 : Integer;
   end record;
   type Boxes is array (Positive range <>) of Box;

   --  The half-open block column of a cart or road sample, including
   --  a spoke that reaches past the edge of the map.
   function Column (Metres : Float) return Integer with Inline;

   --  Unchecked includes a possible join. Off_Strip can still see
   --  a road from a spoke. Distant cannot see one within Reach_M.
   procedure Prepare (Roads : out Grid; Paths : Boxes; Reach_M : Float);
end Castle.Road_Bounds;
