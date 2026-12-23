separate (Castle.Colony)
procedure Compact_Sill (F : CB.House; Bk : BP_Block) is
   Z : constant Integer := F.Pad - 1;
   U0 : constant Integer := H_U (F, Integer (Bk.X), Integer (Bk.Y));
   V0 : constant Integer := H_V (F, Integer (Bk.X), Integer (Bk.Y));
   Su, Sv : Integer;
   --  From the outer boards to the wall and two more columns of earth.
   --  The far corner of a turned apron can be four grid columns away.
   A : constant := CB.Apron_B;
   Reach : constant Integer := (if Yard_Turned (F) then 4 else A + 1);

   --  Leave every floor cell for its own stroke, even before the planks
   --  arrive. The turned floor reaches the wall centre. Both end doors
   --  have the same span and carry boards through the full wall thickness.
   function Board (U, V : Integer) return Boolean is
      Door : CB.Opening renames F.Openings (1);
      Qu, Qv : Float;
   begin
      CB.Back_Turn (F, Float (U), Float (V), Qu, Qv);
      return CB.Inside_Frame (F, Qu, Qv, (if Yard_Turned (F) then 0.0 else -1.0))
        or else (Qu in -0.5 .. Float (F.W) - 0.5
                 and then Qv in Float (Door.Offset) - 0.5 .. Float (Door.Offset + Door.Width) - 0.5);
   end Board;

   --  Project onto the outer row of boards. Allow a column either way
   --  since a turned design cell can fall between two grid columns.
   function Beside (P, S, Size : Integer) return Boolean is
     (abs (Integer'Max (1, Integer'Min (P, Size - 2)) - S) <= 1);
begin
   if not Is_Store (F) or else Bk.S /= CB.Floor or else Bk.M /= Plank or else Integer (Bk.Z) /= Z then
      return;
   end if;
   CB.Design_Of (F, U0, V0, Su, Sv);
   if Su in 2 .. F.W - 3 and then Sv in 2 .. F.D - 3 then
      return;
   end if;
   for V in V0 - Reach .. V0 + Reach loop
      for U in U0 - Reach .. U0 + Reach loop
         declare
            Du, Dv : Integer;
            X : constant Integer := H_X (F, U, V);
            Y : constant Integer := H_Y (F, U, V);
         begin
            CB.Design_Of (F, U, V, Du, Dv);
            if Du in -A .. F.W - 1 + A and then Dv in -A .. F.D - 1 + A
              and then Du in F.Yard_U0 .. F.Yard_U1 and then Dv in F.Yard_V0 .. F.Yard_V1
              and then Beside (Du, Su, F.W) and then Beside (Dv, Sv, F.D)
              and then not Board (U, V) and then In_Site (F, U, V) and then Level_Of (F, U, V) = Z
              and then Mat (X, Y, Z) in Grass | Dirt
              and then Mat (X, Y, Z + 1) in Air | Tall_Grass | Wild_Grain | Wild_Vegetables
            then
               Cut_Plants (X, Y, Z);
               Write_Src (X, Y, Z, (Mat => Footpath, State => 0));
            end if;
         end;
      end loop;
   end loop;
end Compact_Sill;
