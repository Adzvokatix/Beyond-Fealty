with Castle.Fisher_Huts;
with Castle.Hut_Fittings;

--  Audit the walking map already used by the band. In particular do
--  not install the test room from fisher_hut_check over a real colony.
separate (Colony_Run)
procedure Check_Lake_Walk is
   package C renames Castle.Colony;
   package Huts renames Castle.Fisher_Huts;
   package Hooks renames Castle.Hut_Fittings;
   package Nav renames Castle.Nav;
   package Shore renames C.Fisheries.Shore;
   use type C.Zone_Kind, C.House_Phase, Castle.Buildings.House, Nav.Outcome, Shore.Verdict;
   Home : constant Vec3 := C.Stake;
   Held : constant Nav.Region :=
     Nav.Within_Stacks (Integer (Float'Floor (Home.X / 8.0)), Integer (Float'Floor (Home.Y / 8.0)), C.Ground_Stacks);
   Square : Vec3 := Home;
   N, Legs : Natural := 0;
   Failed : exception;

   procedure Fail (Why : String) with No_Return;
   procedure Fail (Why : String) is
   begin
      Put_Line ("lake walk: FAIL " & Why);
      Set_Exit_Status (1);
      raise Failed;
   end Fail;

   function Point (P : Vec3) return String is
     ("(" & Img (P.X, 2) & "," & Img (P.Y, 2) & "," & Img (P.Z, 2) & ")");

   --  As at designation (Colony.Square_Footing), the post itself need
   --  not be a walking floor. Use one dry place for all trips both ways.
   procedure Find_Square is
      X : constant Integer := Integer (Float'Floor (Home.X / Nav.Cell_M));
      Y : constant Integer := Integer (Float'Floor (Home.Y / Nav.Cell_M));
      Best : Float := Float'Last;
      Floors : Nav.Floor_List;
      Count : Natural;
   begin
      for I in X - 4 .. X + 4 loop
         for J in Y - 4 .. Y + 4 loop
            declare
               P : Vec3 := ((Float (I) + 0.5) * Nav.Cell_M, (Float (J) + 0.5) * Nav.Cell_M, Home.Z);
               D : constant Float := Dot (P - Home, P - Home);
            begin
               if D <= 4.0 and then D < Best then
                  Nav.Floors_At (I, J, Count, Floors);
                  for F of Floors (1 .. Count) loop
                     P.Z := Float (F.Z) * 0.25;
                     if F.Speed > 0.0 and then F.Water = 0 and then abs (P.Z - Home.Z) <= 1.0
                       and then D + (P.Z - Home.Z) ** 2 < Best
                     then
                        Best := D + (P.Z - Home.Z) ** 2;
                        Square := P;
                     end if;
                  end loop;
               end if;
            end;
         end loop;
      end loop;
      if Best = Float'Last then
         Fail ("no dry square footing by " & Point (Home));
      end if;
   end Find_Square;

   --  Drawn hovel walls can be crossed slowly as a last resort. Check
   --  every segment against the real wall strips of every lake hut.
   Walls : Nav.Footprints (1 .. C.Max_Houses * Nav.Max_Drawn_Walls);
   Last : Natural := 0;
   procedure Register (Z : Positive; P : Huts.Plan) is
      H : constant Natural := C.Fisheries.Hut_At (Z);
      D : constant Nav.Drawn_House := Huts.Walking (P);
   begin
      if H not in 1 .. C.House_Count then
         Fail ("lot" & Z'Image & " has no house");
      end if;
      declare
         V : constant C.House_View := C.House_At (H);
      begin
         if V.Phase /= C.Standing or else V.Marked then
            Fail ("lot" & Z'Image & " house" & H'Image & " " & V.Phase'Image & " marked " & V.Marked'Image);
         elsif V.Zone /= Z or else C.House_Design (H) /= P.Frame or else (V.Fitted and then not V.Walked_Drawn) then
            Fail ("lot" & Z'Image & " has a different frame or walking map");
         end if;
      end;
      for Q of D.Wall (1 .. D.Walls) loop
         Last := Last + 1;
         Walls (Last) := ((Q (1) + Q (3)) * 0.5, P.U,
                          Dot (Q (2) - Q (1), P.U) * 0.5, Dot (Q (4) - Q (1), P.V) * 0.5);
      end loop;
   end Register;

   procedure Inspect (Z : Positive; S : Shore.Site; P : Huts.Plan) is
      Label : constant String := "lot" & Z'Image & " way" & S.Way'Image;
      Through_M : constant Float := Float (P.Frame.Openings (1).Width - 1) * 0.125;
      There, Back : Nav.Route;
      Verdict : Shore.Verdict;
      Village, Coast : Float;

      procedure Leg (Name : String; R : Nav.Route; A, B : Vec3; Door : Boolean := False) is
         Crossings : Natural := 0;
      begin
         if R.Result /= Nav.Found or else R.N < 2 or else R.Pts (1).P /= A or else R.Pts (R.N).P /= B then
            Fail (Label & " " & Name & " " & Point (A) & " to " & Point (B) & " " & R.Result'Image
                  & (if R.N = 0 then "" else " from " & Point (R.Pts (1).P) & " to " & Point (R.Pts (R.N).P)));
         end if;
         for K in 2 .. R.N loop
            declare
               F : Vec3 renames R.Pts (K - 1).P;
               T : Vec3 renames R.Pts (K).P;
               U : constant Float := Dot (F - P.Threshold, P.V);
               V : constant Float := Dot (T - P.Threshold, P.V);
            begin
               if (for some Wall of Walls (1 .. Last) => not Nav.Clear_Of (F, T, Wall)) then
                  Fail (Label & " " & Name & " cuts a wall from " & Point (F) & " to " & Point (T));
               end if;
               if Door and then (U < 0.0) /= (V < 0.0) then
                  declare
                     Step : constant Vec3 := F + (T - F) * (U / (U - V));
                  begin
                     if abs Dot (Step - P.Threshold, P.U) > Through_M + 0.001
                       or else abs (Step.Z - P.Threshold.Z) > 0.001
                     then
                        Fail (Label & " " & Name & " missed the threshold at " & Point (Step));
                     end if;
                     Crossings := Crossings + 1;
                  end;
               end if;
            end;
         end loop;
         if Door and then Crossings /= 1 then
            Fail (Label & " " & Name & " crossed the threshold" & Crossings'Image & " times");
         end if;
         Legs := Legs + 1;
      end Leg;

      procedure Room (Name : String; Feet : Vec3; Door : Boolean := False) is
         function Go (A, B : Vec3) return Nav.Route is
           (Nav.Plan (A, B, Budget => 256, Within => Held, Wade => 0, Refuse => True));
      begin
         Leg (Name, Go (P.Inside, Feet), P.Inside, Feet, Door);
         Leg (Name, Go (Feet, P.Inside), Feet, P.Inside, Door);
      end Room;
   begin
      Shore.Village_Access (W, S, Square, Held, There, Back, Verdict, Built => True,
                            Weight => Nav.Heuristic_Weight * (if C.Path_Pull then C.Path_Pull_X else 1.0));
      if Verdict /= Shore.Suitable then
         Fail (Label & " square " & Point (Square) & " and landing " & Point (S.Landing) & " " & Verdict'Image);
      end if;
      Leg ("village", There, Square, P.Landing);
      Leg ("village", Back, P.Landing, Square);
      Village := Nav.Length (There) + Nav.Length (Back);
      Shore.Approach (W, S, Held, There, Back, Verdict, Built => True);
      if Verdict /= Shore.Suitable then
         Fail (Label & " landing " & Point (S.Landing) & " and cast " & Point (S.Stand.Feet) & " " & Verdict'Image);
      end if;
      Leg ("shore", There, P.Landing, S.Stand.Feet);
      Leg ("shore", Back, S.Stand.Feet, P.Landing);
      Coast := Nav.Length (There) + Nav.Length (Back);
      Room ("door", P.Landing, Door => True);
      Room ("bed", P.Bed_Stand);
      Room ("rod right", Huts.Rod_Feet (P, True));
      Room ("rod left", Huts.Rod_Feet (P, False));
      Room ("hearth", P.Hearth_Stand);
      Room ("rack", P.Rack_Stand);
      for I in Hooks.Hook_Id loop
         if Hooks.At_Rail (P, I) /= P.Rack_Stand then
            Room ("hook" & I'Image, Hooks.At_Rail (P, I));
         end if;
      end loop;
      Put_Line ("lake walk: " & Label & " round trips square " & Img (Village, 2) & " m shore "
                & Img (Coast, 2) & " m cast " & Point (S.Stand.Feet));
   end Inspect;
begin
   for Z in 1 .. C.Zone_Count loop
      if C.Zone_At (Z).Kind = C.Fisher_Zone then
         declare
            S : constant Shore.Site := C.Fisheries.Site_At (Z);
         begin
            if S.Result /= Shore.Suitable then
               Fail ("lot" & Z'Image & " has no valid shore");
            end if;
            Register (Z, Huts.Design (S));
            N := N + 1;
         end;
      end if;
   end loop;
   if N = 0 then
      Fail ("no lake huts");
   end if;
   Find_Square;
   for Z in 1 .. C.Zone_Count loop
      if C.Zone_At (Z).Kind = C.Fisher_Zone then
         declare
            S : constant Shore.Site := C.Fisheries.Site_At (Z);
         begin
            Inspect (Z, S, Huts.Design (S));
         end;
      end if;
   end loop;
   Put_Line ("lake walk: PASS" & N'Image & " huts," & Legs'Image & " exact legs");
exception
   when Failed => null;
end Check_Lake_Walk;
