--  Real terrain, CPU figure submission. No window or streamed stacks.
with Ada.Command_Line;
with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Ada.Text_IO; use Ada.Text_IO;
with Castle.Birds; use Castle.Birds;
with Castle.Fields;
with Castle.Figures;
with Castle.Herds;
with Castle.Maps;
with Castle.Math; use Castle.Math;
with Castle.Worldgen;

procedure Bird_Check is
   package F renames Castle.Figures;
   package H renames Castle.Herds;
   use type H.Bytes;
   W : Castle.Maps.World;
   Eye : constant Vec3 := (1_222.0, 1_050.0, 25.0);
   Seconds : constant Long_Float := (19.0 * 24.0 + 7.0) * 60.0;
   Seen, Moving, Flaps : Natural := 0;
   Sound, Clear : Boolean := True;
   Failed : Natural := 0;
   Best : Float := Float'Last;
   Place : Vec3;
   Focus : Vec3;
   Time : Long_Float := 0.0;

   procedure Check (OK : Boolean; What : String) is
   begin
      Put_Line ((if OK then "  ok    " else "  FAIL  ") & What);
      if not OK then
         Failed := Failed + 1;
      end if;
   end Check;

   procedure Describe (B : Bird) is
      R : Vec3 renames B.Where;
      Z : constant Float := Castle.Fields.Sample (W.Height.all, R.X, R.Y);
   begin
      Put_Line ("bird" & R.X'Image & R.Y'Image & " aim" & Float'Image (R.Z - Z) &
                " heading" & B.Heading'Image & " size" & B.Size'Image);
   end Describe;

   procedure Watch (At_Eye : Vec3; T : Long_Float) is
      A : constant Bird_List := Survey (W, At_Eye, T, 0.5);
      B : constant Bird_List := Survey (W, At_Eye, T + 0.02, 0.5);
   begin
      if A.Count /= B.Count then
         Sound := False;
         return;
      end if;
      for I in 1 .. A.Count loop
         declare
            P : Bird renames A.Items (I);
            Q : Bird renames B.Items (I);
            R : constant Vec3 := P.Where;
            D : constant Vec3 := Q.Where - R;
            Advance : constant Float := D.X * Cos (P.Heading) + D.Y * Sin (P.Heading);
            D2 : constant Float := (R.X - At_Eye.X) ** 2 + (R.Y - At_Eye.Y) ** 2;
         begin
            Seen := Seen + 1;
            Sound := Sound and then abs P.Wing <= Max_Wing and then abs P.Bank <= Max_Bank
              and then abs P.Heading <= 3.142 and then Dot (D, D) <= 1.0 and then Advance >= -0.001;
            if Advance > 0.001 then
               Moving := Moving + 1;
            end if;
            if abs (P.Wing - Q.Wing) > 0.001 and then abs (P.Tip - Q.Tip) > 0.001 then
               Flaps := Flaps + 1;
            end if;
            Clear := Clear and then R.Z > Castle.Fields.Sample (W.Height.all, R.X, R.Y)
              and then R.Z > Castle.Fields.Sample (W.Water.all, R.X, R.Y);
            if D2 < Best and then T = Seconds then
               Best := D2;
               Place := R;
               Focus := At_Eye;
               Time := T;
            end if;
         end;
      end loop;
   end Watch;
begin
   Castle.Worldgen.Create (1, W, Report => False);
   H.Open_World (W);
   Check (Survey (W, Eye, Seconds, -0.5).Count = 0 and then Survey (W, Eye, Seconds, 0.0).Count = 0,
          "quiet at night");
   Check (Survey (W, (-1_000.0, -1_000.0, 60.0), Seconds, 0.5).Count = 0,
          "no imaginary woodland beyond the map");
   declare
      Before : constant H.Bytes := H.Save;
      First : constant Bird_List := Survey (W, Eye, Seconds, 0.5);
   begin
      for I in 1 .. First.Count loop
         Describe (First.Items (I));
      end loop;
      for X in 0 .. 16 loop
         for Y in 0 .. 16 loop
            declare
               P : constant Vec3 := (Float (X * 128), Float (Y * 128), 38.0);
            begin
               Watch (P, Seconds);
               Watch (P, Seconds + 17.25);
               Watch (P, Seconds + 85_000_000.0);
            end;
         end loop;
      end loop;
      Check (Seen > 0 and then Moving > Seen / 2 and then Flaps > 0 and then Sound,
             "forward flight, wing beats and bounded turns across the map");
      Check (Clear, "above the terrain and water");
      Check (First = Survey (W, Eye, Seconds, 0.5), "return to the same round after panning");
      if Best < Float'Last then
         Put_Line ("Seed 1 eye" & Focus.X'Image & Focus.Y'Image & " bird" &
                   Place.X'Image & Place.Y'Image & Place.Z'Image);
         declare
            Sample : constant Bird_List := Survey (W, Focus, Time, 0.5);
            Dawn : constant Bird_List := Survey (W, Focus, Time, Full_Light * 0.5);
            Looks : Natural;
         begin
            Check (Dawn.Count > 0 and then Dawn.Items (1).Size > 0.0
                   and then Dawn.Items (1).Size < Sample.Items (1).Size
                   and then Dawn.Items (1).Where = Sample.Items (1).Where,
                   "gradual dawn at the same place in the flight");
            for I in 1 .. Sample.Count loop
               if Sample.Items (I).Where = Place then
                  Describe (Sample.Items (I));
               end if;
            end loop;
            F.Begin_Frame;
            Submit (W, Focus, Time, 0.5);
            Looks := F.Looks_Used;
            Check (Castle.Birds.Count = Sample.Count and then F.Draw_Box_Count > 0 and then F.Blob_Count = 0,
                   "visible in the shared figure pass with no shadow on a distant floor");
            for K in 1 .. 64 loop
               F.Begin_Frame;
               Submit (W, Focus, Time + Long_Float (K) * 0.1, 0.5);
            end loop;
            Check (F.Looks_Used = Looks, "reuses the same figure looks");
            F.Begin_Frame;
            F.Figure_Count := F.Max_Figures;
            Submit (W, Focus, Time, 0.5);
            Check (Castle.Birds.Count = 0 and then F.Draw_Box_Count = 0, "yields to a full frame");
            F.Begin_Frame;
            Submit (W, Focus, Time, -0.1);
            Check (Castle.Birds.Count = 0 and then F.Draw_Box_Count = 0, "night clears the last submission");
         end;
      end if;
      Check (Before = H.Save, "looking at birds leaves the hunt unchanged");
   end;
   Put_Line ("samples" & Seen'Image & " moving" & Moving'Image & " beating wings" & Flaps'Image);
   if Failed > 0 then
      Ada.Command_Line.Set_Exit_Status (1);
   end if;
end Bird_Check;
