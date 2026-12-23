separate (Castle.Colony)
procedure Dress_Approach (K : Positive; X0, Y0, X1, Y1, Near : Integer) is
   S : Path_Seg renames Path_List (K);
   Half : constant Float := Path_Width_M / 2.0;
   --  The two wheels can take different lines on a turn. A metre
   --  beyond the path leaves room for the outside wheel to swing.
   Reach : constant Float := Half + 1.0;

   function Free (X, Y : Integer) return Boolean is
     (Zone_Of_Block (X, Y) = 0 and then not Strip_Kept (X, Y) and then not In_A_Lot (X, Y)
      and then not Cart_On_Block (X, Y)
      and then (for all R of Zones (1 .. N_Zones) => R.Purpose /= Farmstead or else
                  (for all A of R.Fields.Strips (1 .. Agr.Limit (R.Fields)) => not Agr.Marked (A) or else
                     not Agr.Inside (A, (Center_M (X), Center_M (Y), 0.0)))));

   --  Flare the exposed shoulder of a loading place about its own
   --  entrance. At a stable the stalls leave the outer end for carts.
   --  Project each column back to the finished track, never to an
   --  earlier bit of shoulder. A cut or fill cannot spread up a hill.
   procedure Apron (Z : Positive) is
      F : constant Box_Frame := Zone_Path_Frame (Z);
      Start : constant Float := (if Zones (Z).Stalls then Plan_Of (Z).Bu1 else 0.0);
      Mid : constant Float := (Start + F.L) * 0.5;
      Run : constant Float := Float'Min (1.5, (F.L - Start) * 0.25);
   begin
      if abs ((S.B.X - S.A.X) * F.Nx + (S.B.Y - S.A.Y) * F.Ny) > 0.01
        or else abs Box_V (F, S.A.X, S.A.Y) > 0.125
        or else Float'Min (Box_U (F, S.A.X, S.A.Y), Box_U (F, S.B.X, S.B.Y)) > F.L
        or else Float'Max (Box_U (F, S.A.X, S.A.Y), Box_U (F, S.B.X, S.B.Y)) < 0.0
      then
         return;
      end if;
      for X in X0 - Blocks_Per_Meter .. X1 + Blocks_Per_Meter loop
         for Y in Y0 - Blocks_Per_Meter .. Y1 + Blocks_Per_Meter loop
            declare
               U : constant Float := Box_U (F, Center_M (X), Center_M (Y));
               V : constant Float := -Box_V (F, Center_M (X), Center_M (Y));
               D : constant Float := Float'Max (0.0, abs (U - Mid) - Run);
               R2 : constant Float := D * D + V * V;
            begin
               if V > Half and then R2 <= Reach * Reach and then Free (X, Y) and then not Path_Strip (X, Y) then
                  declare
                     Px : constant Integer := B (F.Ox + U * F.Ux - (Half - 0.2) * F.Nx);
                     Py : constant Integer := B (F.Oy + U * F.Uy - (Half - 0.2) * F.Ny);
                     Row : constant Integer := Ground_Row (Px, Py, Near);
                     Own : constant Integer := Ground_Row (X, Y, Near);
                     Inner : constant Boolean := R2 <= (Reach - 0.25) ** 2;
                  begin
                     if Row >= 0 and then Mat (Px, Py, Row) = Footpath
                       and then Own > 0 and then abs (Own - Row) <= 1 and then Mat (X, Y, Own) in Grass | Dirt
                       and then Mat (X, Y, Own + 1) in Air | Tall_Grass
                       and then Mat (X, Y, Own + 2) in Air | Tall_Grass
                       and then (Own <= Row or else not Inner or else Mat (X, Y, Row) in Dirt | Grass)
                     then
                        Cut_Plants (X, Y, Own);
                        if Inner and then Row /= Own then
                           Write_Src (X, Y, Own, (Mat => (if Row > Own then Dirt else Air), State => 0));
                        end if;
                        Write_Src (X, Y, (if Inner then Row else Own),
                                   (Mat => (if Inner then Footpath else Dirt), State => 0));
                     end if;
                  end;
               end if;
            end;
         end loop;
      end loop;
   end Apron;
begin
   --  A road laid later can meet a finished stair. Rebed just the
   --  tread in its wheel tracks. Keep the masonry supporting the road
   --  and the retaining strips either side. Step_Seams grades the join.
   if (for some J in 1 .. N_Paths => Runs_Beside (Path_List (J), S)) then
      for X in X0 - Blocks_Per_Meter .. X1 + Blocks_Per_Meter loop
         for Y in Y0 - Blocks_Per_Meter .. Y1 + Blocks_Per_Meter loop
            if In_Square_Path (X, Y) and then Carriageway (X, Y) and then Free (X, Y) then
               declare
                  Row : constant Integer := Ground_Row (X, Y, Near);
               begin
                  if Row >= 0 and then Mat (X, Y, Row) = Fieldstone and then Mat (X, Y, Row + 1) = Air then
                     Write_Src (X, Y, Row, (Mat => Footpath, State => 0));
                  end if;
               end;
            end if;
         end loop;
      end loop;
   end if;
   for Z in 1 .. N_Zones loop
      if Zones (Z).Placed and then Zones (Z).Kind in Stable_Zone | Stockpile_Zone then
         Apron (Z);
      end if;
   end loop;
end Dress_Approach;
