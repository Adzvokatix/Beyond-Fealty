separate (Castle_Game)
procedure Show_Deer is
   use type U64;
   package Sight renames Castle.Deer_Sight;
   Winter : constant Boolean := Force_Winter
     or else Castle.Climate."=" (Castle.Climate.Season_Of (Castle.Climate.Day_Of_Year (Game_Clock)),
                                 Castle.Climate.Winter);
   T : constant Float := Castle.Colony.Blend;
   Next : Deer_Pictures := [others => 0];
   Seen : array (Deer_Anim'Range) of Sight.Sighting;

   function Available (P : Vec3) return Boolean is
      C : Castle.Water.Column;
      Ready : Boolean;
      Z : constant Integer := Integer (P.Z * 4.0);
   begin
      Castle.World_Blocks.Ground (Integer (Float'Floor (P.X * 4.0)), Integer (Float'Floor (P.Y * 4.0)), C, Ready);
      return Ready and then (for some I in 1 .. C.N =>
        abs (C.S (I).Floor - Z) <= 1 and then C.S (I).Water = 0 and then C.S (I).Ceil - C.S (I).Floor >= 6);
   end Available;
begin
   Sight.Survey (Cam.X, Cam.Y, View_M - 8.0, Game_Clock, Available'Access);

   --  A family can enter the working simulation in plain sight. Keep
   --  its animated pose and planted feet when the hunt slots take over.
   for K in 1 .. Sight.Last loop
      if Sight.Present (K) then
         Seen (K) := Sight.Read (K, T);
         if Deer_Anim (K) /= 0 and then Deer_Key (K) = Seen (K).Seed then
            Next (K) := Deer_Anim (K);
            Deer_Anim (K) := 0;
         else
            for J in Deer_Anim'Range loop
               if Deer_Anim (J) /= 0 and then Deer_Key (J) = Seen (K).Seed then
                  Next (K) := Deer_Anim (J);
                  Deer_Anim (J) := 0;
                  exit;
               end if;
            end loop;
         end if;
      end if;
   end loop;
   for A of Deer_Anim loop
      if A /= 0 then
         Castle.Animals.Remove (A);
      end if;
   end loop;
   Deer_Anim := Next;
   for K in 1 .. Sight.Last loop
      declare
         S : Sight.Sighting renames Seen (K);
         A : Natural renames Deer_Anim (K);
      begin
         if S.Present then
            Deer_Key (K) := S.Seed;
            if A = 0 then
               A := Castle.Animals.Spawn (S.Kind, S.Feet, S.Facing, S.Seed, Winter);
            end if;
            if A > 0 then
               Castle.Animals.Restyle (A, S.Kind);
               Castle.Animals.Set_Winter (A, Winter);
               Castle.Animals.Drive (A, S.Feet, S.Activity);
            end if;
         end if;
      end;
   end loop;
end Show_Deer;
