with Castle.Nav;

package body Castle.Domestic is
   function Layout (F : Castle.Buildings.House) return Plan is
      use Castle.Buildings;
      Door : constant Integer := F.Openings (1).Offset;
      Side : constant Float := Float (F.W - 1);
      --  Under the window. A left door leaves the right end for
      --  a workshop, even if the joiner moves into this house later.
      Table_U : constant Float :=
        (if Door < 8 then Side - 9.50
         elsif F.Bay = Left_Bay then 4.25 + Float (Bay_B)
         else 4.25);
      --  Use the short wall to the right of a middle door. For an
      --  end door use the same pier as the table, past its far leg.
      --  Leave the jamb of a future workroom clear behind the cover.
      --  With a left door, split the gap between the table edge
      --  (9.5 - 2.4 blocks) and the inner wall (0.5 blocks).
      Inset : constant Float :=
        (if Door < 8 then 3.80 elsif Door > F.W / 2 then 9.25 else 4.25);
      --  Under the diagonal return, move inwards along the wall.
      Depth : constant Float := (if F.Bay = Right_Bay then 5.0 else 2.60);
   begin
      return (Table => (Table_U, 2.0), Hearth => (Side - Inset, Depth));
   end Layout;

   function Workshop_Stance (Fire : Vec3; Room : Castle.Workrooms.Plan) return Vec3 is
      package WR renames Castle.Workrooms;
      package N renames Castle.Nav;
      Straight : constant Vec3 := Fire + Room.X * 0.70;
      Clearance : constant Float := Dot (Fire - Room.Origin, Room.Y) - WR.Near_Jamb - WR.Half_Post;
      Wall : constant N.Kept_Corners := WR.Footprint (Room, WR.EQ.Frame_Passage);
      function Open (P : Vec3) return Boolean is
         X : constant Float := Float'Floor (P.X / N.Cell_M) * N.Cell_M;
         Y : constant Float := Float'Floor (P.Y / N.Cell_M) * N.Cell_M;
      begin
         return not N.Overlap (Wall, [(X, Y, P.Z), (X + N.Cell_M, Y, P.Z),
                                    (X + N.Cell_M, Y + N.Cell_M, P.Z), (X, Y + N.Cell_M, P.Z)]);
      end Open;
   begin
      if Clearance >= 0.34 and then Open (Straight) then
         return Straight;
      end if;
      --  A clear point alone can still share a walking cell with a post.
      --  Try a crouch beside it, then another handspan towards the aisle.
      for I in 0 .. 5 loop
         declare
            Q : constant Vec3 := Fire + Room.Y * (0.34 - Clearance + Float (I) * 0.05);
            P : constant Vec3 := Q + Room.X * 0.60;
         begin
            if Open (P) then
               return P;
            elsif Open (Q + Room.X * 0.50) then
               return Q + Room.X * 0.50;
            end if;
         end;
      end loop;
      return Straight;
   end Workshop_Stance;

   function Workshop_Row (F : Castle.Buildings.House) return Sleeping_Row is
      package WR renames Castle.Workrooms;
      Back : constant Float := Float (F.D - 1);
      --  The joiner's bench is three blocks off the right wall.
      Clear_M : constant Float := Float (F.W - 4) * 0.25 - WR.Screen - WR.Half_Post;
   begin
      if Clear_M >= 3.5 then
         --  Keep 1.75 m in front of the sleepers for the trestle and stool.
         return (False, (2.55, Back - 4.0), Float'Max (0.0, 4.75 - Back * 0.25));
      end if;
      --  Deeper houses have room for the row down the left wall.
      --  The pillow is two metres behind the standing mark. Keep its
      --  end at least 7.5 cm clear of the joiner's screen.
      return (True, (4.0, Back - 2.55), Float'Max (0.0, 3.075 - Clear_M));
   end Workshop_Row;

   function Standing_Place (Row : Sleeping_Row; Slot : Positive) return Site is
      --  A full 80 cm pallet and half a centimetre between mats.
      Offset : constant Float := Float (Slot - 1) * 3.22;
   begin
      return (if Row.Along_Left then (Row.First.U, Row.First.V - Offset)
              else (Row.First.U + Offset, Row.First.V));
   end Standing_Place;
end Castle.Domestic;
