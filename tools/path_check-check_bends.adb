separate (Path_Check)
procedure Check_Bends is
   Trips, Missed, Earlier : Natural := 0;
   Peak, Before : Float := 0.0;
   --  Half the width plus half a block for the stepped outline.
   Edge : constant := 0.625;
   --  A metre of beaten earth between a bank and grass. Shift the
   --  junction by one block relative to the half-metre walking grid.
   procedure Bend (Right_Angle, Turned, Slope, Bank : Boolean; Shift_X, Shift_Y : Integer) is
      C : constant Vec3 := P (24.0 + 0.25 * Float (Shift_X), 24.0 + 0.25 * Float (Shift_Y));
      F : constant Vec3 := (if Turned then (Sqrt (0.5), -Sqrt (0.5), 0.0) else (1.0, 0.0, 0.0));
      T : constant Vec3 := (if Right_Angle then (-F.Y, F.X, 0.0)
                            elsif Turned then (1.0, 0.0, 0.0) else (Sqrt (0.5), Sqrt (0.5), 0.0));
      A : Vec3 := C - F * 8.0;
      Z : Vec3 := C + T * 8.0;
      function From_Path (Q : Vec3) return Float is
        (Float'Min (Straight (Q, C + F * Float'Min (0.0, Dot (Q - C, F))),
                    Straight (Q, C + T * Float'Max (0.0, Dot (Q - C, T)))));
      --  Step the meadow and the path together.
      function Grade (Q : Vec3) return Integer is
         D : constant Vec3 := Q - C;
         Along : constant Float := (if Turned then D.X * Sqrt (2.0) else D.X + D.Y);
      begin
         return (if Slope then Integer'Max (0, Integer (Float'Floor ((Along + 8.1) / 5.0))) else 0);
      end Grade;
      function Outside (Q : Vec3) return Boolean is
        ((Q.Y - C.Y) * F.X < (Q.X - C.X) * F.Y and then (Q.Y - C.Y) * T.X < (Q.X - C.X) * T.Y);
   begin
      Meadow;
      for X in B (12.0) .. B (37.0) loop
         for Y in B (12.0) .. B (37.0) loop
            declare
               Q : constant Vec3 := P ((Float (X) + 0.5) * 0.25, (Float (Y) + 0.5) * 0.25);
               G : constant Integer := Ground_Row - 1 + Grade (Q);
               D : constant Float := From_Path (Q);
            begin
               for K in Ground_Row - 1 .. G - 1 loop
                  Test_World.Set (X, Y, K, Dirt);
               end loop;
               Test_World.Set (X, Y, G, (if D <= 0.5 then Footpath else Grass));
               if Bank and then Outside (Q) and then D > 0.5 then
                  for K in G .. G + 4 loop
                     Test_World.Set (X, Y, K, Fieldstone);
                  end loop;
               end if;
            end;
         end loop;
      end loop;
      Changed_World;
      A.Z := A.Z + 0.25 * Float (Grade (A));
      Z.Z := Z.Z + 0.25 * Float (Grade (Z));
      for Back in Boolean loop
         declare
            function Trip return Route is (if Back then Plan (Z, A) else Plan (A, Z));
            function Distance (R : Route) return Float is
               Gap : Float := 0.0;
               function Measure (X, Y, H : Float) return Boolean is
                  pragma Unreferenced (H);
               begin
                  Gap := Float'Max (Gap, From_Path (P (X, Y)));
                  return True;
               end Measure;
               function Walked is new Every_Spot (Measure);
            begin
               if R.Result /= Found or else R.N < 2 or else not Still_Good (R, 1) or else not Walked (R) then
                  return Float'Last;
               end if;
               return Gap;
            end Distance;
            Old, Gap : Float;
         begin
            Set_Path_Bends (False);
            Old := Distance (Trip);
            Set_Path_Bends (True);
            Gap := Distance (Trip);
            Trips := Trips + 1;
            Peak := Float'Max (Peak, Gap);
            Before := Float'Max (Before, Old);
            if Old > Edge then
               Earlier := Earlier + 1;
            end if;
            if Gap > Edge then
               Missed := Missed + 1;
               Put_Line ("    outside bend, right angle " & Right_Angle'Image & ", rotated " & Turned'Image
                         & ", slope " & Slope'Image & ", bank " & Bank'Image & ", offset" & Shift_X'Image
                         & Shift_Y'Image & ", return " & Back'Image & ", gap " & Img (Gap, 3));
            end if;
         end;
      end loop;
   end Bend;
begin
   Set_Path_Pull (1.5);
   for Right in Boolean loop
      for Slope in Boolean loop
         for Bank in Boolean loop
            for X in 0 .. 1 loop
               for Y in 0 .. 1 loop
                  Bend (Right, False, Slope, Bank, X, Y);
                  Bend (Right, True, Slope, Bank, X, Y);
               end loop;
            end loop;
         end loop;
      end loop;
   end loop;
   Check (Trips = 128 and then Missed = 0 and then Earlier > 0 and then Before < Float'Last,
          "street bends, off the path" & Missed'Image & " of" & Trips'Image & " walks, furthest "
          & Img (Peak, 3) & " m from the middle, previously" & Earlier'Image & " and " & Img (Before, 3) & " m");

   --  Two 15 m legs. A door a metre back is served by the road.
   --  Two metres back, cutting across the grass pays even at full pull.
   for Slope in Boolean loop
      Meadow;
      for X in B (8.0) .. B (44.0) loop
         for Y in B (8.0) .. B (44.0) loop
            declare
               Rise : constant Integer := (if Slope then Integer'Max (0, (X + Y - 164) / 24) else 0);
               G : constant Integer := Ground_Row + Rise - 1;
            begin
               for K in Ground_Row - 1 .. G - 1 loop
                  Test_World.Set (X, Y, K, Dirt);
               end loop;
               Test_World.Set (X, Y, G,
                 (if (Y in 58 .. 61 and then X <= 121) or else (X in 118 .. 121 and then Y >= 58)
                  then Footpath else Grass));
            end;
         end loop;
      end loop;
      Changed_World;
      for Gap in 0 .. 2 loop
         declare
            A : constant Vec3 := P (15.0, 15.0 + Float (Gap));
            Z : constant Vec3 := P (30.0 - Float (Gap), 30.0, Ground_M + (if Slope then 0.75 else 0.0));
            function Near_Bend (X, Y, H : Float) return Boolean is
               pragma Unreferenced (H);
            begin
               return X > 29.35 and then Y < 15.65;
            end Near_Bend;
            function Takes_Bend is new Some_Spot (Near_Bend);
            R : constant Route := Plan (A, Z);
         begin
            Check (R.Result = Found and then Still_Good (R, 1) and then Takes_Bend (R) = (Gap <= 1)
                   and then (Gap < 2 or else Length (R) < 20.0),
                   (if Slope then "uphill" else "flat") & " with" & Gap'Image & " m setback, "
                   & (if Gap < 2 then "takes the bend" else "cuts across grass") & ", " & Img (Length (R), 1) & " m");
         end;
      end loop;
   end loop;
   --  A kit cart closes the only entrance to a small bay. The static
   --  walking map still has a route. Moving the cart must free it at once.
   declare
      A : constant Vec3 := P (20.25, 16.25);
      Z : constant Vec3 := P (20.25, 20.75);
      Cart : Footprint := (P (20.25, 20.25), (1.0, 0.0, 0.0), 0.95, 0.21);
      Blocked, Earlier_Way, Opened : Route;
      Expanded, Was : Natural;
   begin
      Meadow;
      Fill (19.5, 20.0, 21.0, 21.5, Ground_Row, Ground_Row + 7, Granite);
      Fill (20.0, 20.0, 20.5, 21.0, Ground_Row, Ground_Row + 7, Air);
      Set_Path_Bends (False);
      Earlier_Way := Plan (A, Z, Avoid => Cart);
      Was := Last_Stats.Looked_At;
      Set_Path_Bends (True);
      Blocked := Plan (A, Z, Avoid => Cart);
      Expanded := Last_Stats.Looked_At;
      Cart.Middle.X := Cart.Middle.X + 2.0;
      Opened := Plan (A, Z, Avoid => Cart);
      Check (Blocked.Result = Partial and then Blocked.N > 1 and then Earlier_Way.Result = Partial
             and then Blocked.Pts (Blocked.N).P = Earlier_Way.Pts (Earlier_Way.N).P
             and then Expanded * 4 < Was and then Opened.Result = Found and then Still_Good (Opened, 1),
             "cart blocking the door, same nearest spot in" & Expanded'Image & " floors, previously"
             & Was'Image & ", then walks in when it moves");

      --  The same cart against a long wall leaves a way around either
      --  end. A failed local approach must never rule out the detour.
      Meadow;
      Fill (1.0, 20.0, 53.0, 20.5, Ground_Row, Ground_Row + 7, Granite);
      Fill (20.0, 20.0, 20.5, 20.5, Ground_Row, Ground_Row + 7, Air);
      Cart.Middle.X := 20.25;
      Opened := Plan (A, Z, Avoid => Cart);
      Check (Opened.Result = Found and then Length (Opened) > 38.0 and then Still_Good (Opened, 1),
             "walks round the wall to the open side of the cart, " & Img (Length (Opened), 2) & " m");
   end;
   Set_Path_Pull (1.0);
end Check_Bends;
