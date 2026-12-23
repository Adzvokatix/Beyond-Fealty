with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;

package body Castle.Piles is
   Up : constant Vec3 := (0.0, 0.0, 1.0);

   function Hive_Offset (Number : Positive; Turn : Float; Honey : Boolean) return Vec3 is
      --  Fill the centre and four neighbours first, then the corners.
      type Slot is record
         X, Y : Integer;
      end record;
      Slots : constant array (0 .. 8) of Slot :=
        [(0, 0), (1, 0), (-1, 0), (0, 1), (0, -1), (-1, 1), (1, -1), (1, 1), (-1, -1)];
      P : constant Slot := Slots ((Number - 1) mod Slots'Length);
      Tier : constant Natural := (Number - 1) / Slots'Length;
      Rise : constant Float := (if Honey then 0.215 else 0.117);
      X : constant Float := Float (P.X) * 0.26;
      Y : constant Float := Float (P.Y) * 0.26;
      C : constant Float := Cos (Turn);
      S : constant Float := Sin (Turn);
   begin
      return (X * C - Y * S, X * S + Y * C, Hive_Boards_M + Float (Tier) * Rise);
   end Hive_Offset;

   function By_Door (Door, Across, Inward : Vec3; Left, Right : Float; Kind : Goods) return Bed is
      --  Keep both jambs and the metre-wide approach clear. At a
      --  corner door put all three stacks on the roomier side. At
      --  a central door the straw goes across the aisle from the logs.
      Side : constant Float := (if Right >= Left then 1.0 else -1.0);
      Offset : constant Float :=
        (case Kind is
            when Logs => 1.0,
            when Stones => 1.875,
            when Sheaves => (if Float'Min (Left, Right) >= 1.75 then -1.0 else 2.75));
   begin
      --  Three quarter-metre columns just behind the wall. This
      --  first metre of the lot is often level before the rest is cut.
      return (Door + Across * (Side * Offset) + Inward * 0.625,
              Arctan (Inward.Y, Inward.X), 0.72, 0.72, False);
   end By_Door;

   function Stand (Piece : Castle.Poses.Frame; Ground_Z : Float; Facing : Vec3;
                   Hand : Castle.Bodies.Side; Shift : Float := 0.0) return Vec3 is
      High : constant Boolean := Piece.O.Z - Ground_Z > High_M;
      Off : constant Float := (case Hand is when Castle.Bodies.Left => 1.0, when Castle.Bodies.Right => -1.0);
      Back : constant Float := (if High then 0.58 + 0.5 * Sqrt (Dot (Piece.X, Piece.X)) else 0.78);
      Right : constant Vec3 := Cross (Facing, Up);
   begin
      return (Piece.O.X, Piece.O.Y, Ground_Z) - Facing * Back
        - Right * (if High then 0.34 * Off else Shift);
   end Stand;

   --  Start at the middle so the first piece is in reach from either
   --  side. Add to each side in turn without shifting the others.
   function From_Middle (Slot : Natural; Across : Positive) return Float is
      A : constant Float := 0.5 * Float (Slot + (if (Slot + Across) mod 2 = 0 then 1 else 0));
   begin
      return (if Slot mod 2 = 0 then A else -A);
   end From_Middle;

   function Place (On_Bed : Bed; Kind : Goods; N : Positive; Fullness : Float := 1.0)
                   return Castle.Poses.Frame is
      X : constant Vec3 := (Cos (On_Bed.Turn), Sin (On_Bed.Turn), 0.0);
      Y : constant Vec3 := Cross (Up, X);
      P : constant Vec3 := On_Bed.Centre;
      L : constant Float := On_Bed.Length;
      W : constant Float := On_Bed.Width;
      I : constant Natural := N - 1;
   begin
      case Kind is
         when Logs =>
            declare
               --  Two crossing courses below a tapering stack, or
               --  ten courses of six under cover. Keep the top course
               --  low enough to slide out while standing on the floor.
               Row : constant Positive := (if On_Bed.Sheltered then 6 else 5);
               Across : Positive := Row;
               Tier : Natural := I / Across;
               Slot : Natural := I mod Across;
               Rise : constant Float := (if On_Bed.Sheltered then 0.140 else 0.20);
               Along : Vec3 := X;
               Side : Vec3 := Y;
            begin
               if not On_Bed.Sheltered and then I >= 5 then
                  Along := Y;
                  Side := X * (-1.0);
                  Tier := 1;
                  Slot := I - 5;
                  while Slot >= Across and then Across > 1 loop
                     Slot := Slot - Across;
                     Across := Across - 1;
                     Tier := Tier + 1;
                  end loop;
               end if;
               declare
                  Offset : constant Float := From_Middle (Slot, Across);
                  --  Keep the bark seams visible in a straight course.
                  Span : constant Float := (if On_Bed.Sheltered then Float'Min (W, 0.88) else W);
                  Sign : constant Float := (if (Tier + Slot) mod 2 = 0 then 1.0 else -1.0);
               begin
                  return (Along * (Sign * L), Side * (Sign * Span * 4.9 / Float (Row)), Up * (Rise / 0.20),
                          P + Side * (Offset * Span / Float (Row)) + Up * (Float (Tier) * Rise));
               end;
            end;
         when Sheaves =>
            declare
               --  Spread the sheltered stock over four ties per row
               --  so the worker can get a hand above the last one.
               Row : constant Positive := (if On_Bed.Sheltered then 4 else 3);
               Tier : constant Natural := I / Row;
               Offset : constant Float := From_Middle (I mod Row, Row);
               Scale : constant Float := Float'Min (1.0, W / (0.29 * Float (Row)));
               Size : constant Float := Scale * Sqrt (Fullness);
               Sign : constant Float := (if (Tier + I mod Row) mod 2 = 0 then 1.0 else -1.0);
               --  Roll the knot out to the side so it cannot lift the
               --  next sheaf off the two flat faces of the binding.
               Middle : constant Vec3 := P + Y * (Offset * 0.29 * Scale)
                 + Up * (Float (Tier) * 0.25 * Scale + 0.125 * Size);
            begin
               return (X * (Sign * Float'Min (1.0, L / 0.8)), Up * Size, Y * (-Sign * Size),
                       Middle + Y * (Sign * 0.125 * Size));
            end;
         when Stones =>
            declare
               Tier : constant Natural := I / Stones_Per_Tier;
               --  Build out from the middle four, corners last. Leave
               --  each stone a little play across its narrower face.
               Order : constant array (0 .. 15) of Natural :=
                 [5, 6, 9, 10, 4, 8, 7, 11, 1, 2, 13, 14, 0, 3, 12, 15];
               Slot : constant Natural := Order (I mod Stones_Per_Tier);
               Along : constant Boolean := (Slot + Slot / 4 + Tier) mod 2 = 0;
               Play : constant Float := Float ((I * 3) mod 5 - 2) * 0.05;
               A : constant Float := Float (Slot mod 4) - 1.5 + (if Along then 0.0 else Play);
               B : constant Float := Float (Slot / 4) - 1.5 + (if Along then Play else 0.0);
               S : constant Float := Float'Min (1.0, Float'Min (L, W) / 0.84);
               Centre : constant Vec3 := P + (X * A + Y * B) * (0.21 * S) + Up * (Stone_Rise * Float (Tier));
            begin
               if Along then
                  return (X * S, Y * S, Up, Centre);
               end if;
               return (Y * S, X * (-S), Up, Centre);
            end;
      end case;
   end Place;

   function Divide (Total, Amount, Bundle : Positive; Joined : Float) return Shares is
      Slot : constant Positive := (Total - 1) / Bundle + 1;
      Full : constant Natural := (Total - Amount) / Bundle;
      Remnant : constant Natural := (Total - Amount) mod Bundle;
      U : constant Float := 1.0 - Joined;
      Loose : constant Float := U * U * (3.0 - 2.0 * U);
      Shared : constant Boolean := Slot = Full + 1;
      Start : constant Float := (if Shared then 0.0 else 1.0);
      Part : constant Float := Start + (Float (Remnant) / Float (Bundle) - Start) * Loose ** 2;
      In_Hand : constant Float := Float'Min (1.0, Float (Remnant + Amount) / Float (Bundle) - Part);
   begin
      return (Full, Part, In_Hand, Shared);
   end Divide;

   function Untie (On_Bed : Bed; Total, Amount, Bundle : Positive; At_Stack : Float) return Ties is
      Slot : constant Positive := (Total - 1) / Bundle + 1;
      --  Hold the cut end, gather the stalks, then start pulling.
      T : constant Shares := Divide (Total, Amount, Bundle,
        Float'Max (0.0, Float'Min (1.0, (At_Stack - 0.69) / 0.17)));
      Piece : Castle.Poses.Frame := Place (On_Bed, Sheaves, Slot, T.Moving);
   begin
      if T.Shared and then T.Part > 0.0 then
         --  Split a single tie from the top down. Keep the piece in
         --  hand on top of the smaller bundle forming underneath it.
         Piece.O.Z := Piece.O.Z + 0.25 * Place (On_Bed, Sheaves, Slot, T.Part).Y.Z;
      end if;
      return (T.Full, T.Part, Piece);
   end Untie;

end Castle.Piles;
