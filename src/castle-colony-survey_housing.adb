separate (Castle.Colony)
function Survey_Housing (Line : Pull_View; Rows : Pull_Rows) return Housing_Survey is
   --  The two sides may join the same street, or cut unused lots off it.
   --  Survey both with the real zoning and lot routines, in the same
   --  order as the click. Sketch_Path only appends beyond N_Paths.
   --  Save just the active frontage, never a copy of the whole colony.
   Old_Zones : constant array (1 .. N_Zones) of Zone_Rec := [for Z in 1 .. N_Zones => Zones (Z)];
   Old_Runs  : constant Run_List := Run_List (Runs (1 .. N_Runs));
   Old_Lots  : constant array (1 .. N_Lots) of Lot_Rec := [for K in 1 .. N_Lots => Lots (K)];
   Old_Homes : constant array (1 .. N_Houses) of Natural := [for H in 1 .. N_Houses => Houses (H).Zone];
   Old_Shop  : constant Natural := Shop;
   Old_Paths : constant Natural := N_Paths;
   Old_Pull  : constant Pull_Refused_For := Pull_Refused;
   Old_Kind  : constant Zone_Kind := Pull_Zone_Kind;
   Old_Yard  : constant Boolean := Pull_Zone_Yard;
   Old_Cart  : constant Positive := Cart_In_Way;
   Old_Plan  : constant Lot_Refusal := Plan_Refused;
   Blocked   : constant Natural := Housing_Blocked;
   Already   : constant Boolean := Housing_Is_Housing;
   Open      : constant Boolean := Housing_Open;
   No_Path   : constant Boolean := Housing_No_Path;
   Too_Far   : constant Boolean := Housing_Too_Far;
   Old_Short : constant Boolean := Lots_Are_Short;
   Version   : constant Natural := Zones_Ver;
   Last_Zone : constant Natural := Zoned_Last;
   Last_Join : constant Natural := Joined_Last;
   Left      : constant Natural := Unzone_Left;
   Laid      : constant Float := Pull_Laid_M;
   Gone      : constant Natural := Pull_Gone;
   Taken     : constant Natural := Pull_Zoned;
   Result    : Housing_Survey;
   Ignored   : Natural;

   procedure Restore is
   begin
      N_Zones := Old_Zones'Length;
      for Z in Old_Zones'Range loop
         Zones (Z) := Old_Zones (Z);
      end loop;
      N_Runs := Old_Runs'Length;
      for K in Old_Runs'Range loop
         Runs (K) := Old_Runs (K);
      end loop;
      for H in Old_Homes'Range loop
         Houses (H).Zone := Old_Homes (H);
      end loop;
      Shop := Old_Shop;
      N_Paths := Old_Paths;
      Pull_Refused := Old_Pull;
      Pull_Zone_Kind := Old_Kind;
      Pull_Zone_Yard := Old_Yard;
      Cart_In_Way := Old_Cart;
      Plan_Refused := Old_Plan;
      Housing_Blocked := Blocked;
      Housing_Is_Housing := Already;
      Housing_Open := Open;
      Housing_No_Path := No_Path;
      Housing_Too_Far := Too_Far;
      N_Lots := Old_Lots'Length;
      for K in Old_Lots'Range loop
         Lots (K) := Old_Lots (K);
      end loop;
      Lots_Are_Short := Old_Short;
      Count_Housing;
      Zones_Ver := Version;
      Zoned_Last := Last_Zone;
      Joined_Last := Last_Join;
      Unzone_Left := Left;
      Pull_Laid_M := Laid;
      Pull_Gone := Gone;
      Pull_Zoned := Taken;
      Pull_Memo.Fresh := False;
   end Restore;
begin
   Result.Prior := N_Lots;
   Set_Out_Street (Line, Rows, Ignored, Survey => True);
   if Pull_Zoned > 0 then
      Count_Housing;
      Plan_Lots;
      Result.Ready := True;
      Result.Rows := Pull_Zoned;
      Result.Outlook := Housing_Now;
      for K in 1 .. N_Lots loop
         declare
            F : CB.House renames Lots (K).F;
         begin
            Result.Homes (K) :=
              (Walls => Lot_Drawn_At (K),
               Door => Drawn_Point (F, Float (Mid_Lo (F) + Mid_Hi (F)) / 2.0, -2.5),
               Bay => F.Bay);
         end;
      end loop;
   end if;
   Restore;
   return Result;
exception
   when others =>
      Restore;
      raise;
end Survey_Housing;
