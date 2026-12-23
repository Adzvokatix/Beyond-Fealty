separate (Castle.Colony)
function Yard_Passage (K : Positive; S : Vec3; Along_X : Boolean; Slant : Integer) return Boolean is
   --  A clear line for the horse does not ensure a way out on foot
   --  between two beds and a fence. Compare local exits before and
   --  after parking, using the same 2x2 block cells as the walkers.
   package Nav renames Castle.Nav;
   Radius : constant := 6;  --  3 m each way, including more than a body width past the bed
   subtype Offset is Integer range -Radius .. Radius;
   type Place is record
      X, Y : Offset;
   end record;
   type Mask is array (Offset, Offset) of Boolean;
   Row : array (Offset, Offset) of Integer := [others => [others => -1]];
   Taken : Mask := [others => [others => False]];
   Cx : constant Integer := B (S.X) / Nav.Cell_B;
   Cy : constant Integer := B (S.Y) / Nav.Cell_B;

   function Covers (P : Vec3; Axis : Boolean; Turn, X, Y : Integer) return Boolean is
      U : constant Integer := (Cx + X) * Nav.Cell_B;
      V : constant Integer := (Cy + Y) * Nav.Cell_B;
   begin
      return (for some I in U .. U + Nav.Cell_B - 1 =>
                (for some J in V .. V + Nav.Cell_B - 1 =>
                   Bed_On_Block (P, Axis, I, J, Slant => Turn)));
   end Covers;

   function Exits (Parked : Boolean) return Mask is
      Seen : Mask := [others => [others => False]];
      Queue : array (1 .. (2 * Radius + 1) ** 2) of Place;
      Last : Natural := 0;
      Next : Positive := 1;

      procedure Visit (X, Y, Level : Integer) is
      begin
         if X in Offset and then Y in Offset and then not Seen (X, Y)
           and then Row (X, Y) >= 0 and then abs (Row (X, Y) - Level) <= Nav.Climb_B
           and then not (Parked and then Taken (X, Y))
         then
            Seen (X, Y) := True;
            Last := Last + 1;
            Queue (Last) := (X, Y);
         end if;
      end Visit;
   begin
      for I in Offset loop
         Visit (I, -Radius, Row (I, -Radius));
         Visit (I, Radius, Row (I, Radius));
         Visit (-Radius, I, Row (-Radius, I));
         Visit (Radius, I, Row (Radius, I));
      end loop;
      while Next <= Last loop
         declare
            P : constant Place := Queue (Next);
            Z : constant Integer := Row (P.X, P.Y);
         begin
            Next := Next + 1;
            Visit (P.X - 1, P.Y, Z);
            Visit (P.X + 1, P.Y, Z);
            Visit (P.X, P.Y - 1, Z);
            Visit (P.X, P.Y + 1, Z);
         end;
      end loop;
      return Seen;
   end Exits;
begin
   for X in Offset loop
      for Y in Offset loop
         declare
            Floors : Nav.Floor_List;
            Count : Natural;
         begin
            Nav.Floors_At (Cx + X, Cy + Y, Count, Floors);
            for J in 1 .. Count loop
               if Floors (J).Speed > 0.0 and then Floors (J).Water <= Nav.Wade_B
                 and then abs (Floors (J).Z - B (S.Z)) <= Nav.Climb_B
               then
                  Row (X, Y) := Floors (J).Z;
                  exit;
               end if;
            end loop;
            Taken (X, Y) := Covers (S, Along_X, Slant, X, Y);
         end;
      end loop;
   end loop;
   --  A parked cart already occupies the walking map. Include
   --  the beds whose teams have claimed their destinations too.
   for T of Trains loop
      if T.Leader > 0 and then T.Cart /= K
        and then (T.Leg in 21 .. 26 | 29 or else (T.Leg = 37 and then T.Haul = 0))
        and then Flat_Dist (T.Stand, S) < 7.0
      then
         for X in Offset loop
            for Y in Offset loop
               if Covers (T.Stand, T.Stand_X, T.Stand_Slant, X, Y) then
                  Row (X, Y) := -1;
               end if;
            end loop;
         end loop;
      end if;
   end loop;
   declare
      Before : constant Mask := Exits (False);
      After : constant Mask := Exits (True);
   begin
      return (for all X in Offset =>
                (for all Y in Offset => not Before (X, Y) or else Taken (X, Y) or else After (X, Y)));
   end;
end Yard_Passage;
