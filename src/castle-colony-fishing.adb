with Castle.Surface_Ice;

separate (Castle.Colony)
package body Fishing is
   use type Castle.Maps.Kind_Access;
   use type Castle.Maps.Dir_Access;
   use type FG.Outcome;
   Last : FG.Decision;
   Ice : Float := 0.0;

   procedure Set_Ice (Cover : Float) is
   begin
      Ice := Cover;
   end Set_Ice;

   function Frozen (Target : Vec3) return Boolean is
     (Castle.Surface_Ice.Frozen (Climate_Seed, Ice, Target.X, Target.Y));

   function Available return Boolean is
     (Stake_Set and then River_Map.Kind /= null and then River_Map.Down /= null);

   function On_Hand return Natural is (Lake_Work.Supply);
   function Fallen return Natural is (Drops_N);
   function On_Ground (K : Positive) return Fallen_Catch is (Dropped_Fish (K));

   function Rod (Which : AG.Slot) return Rod_View is (Anglers.View (Which));
   function Borrowed (I : Positive) return Natural is (AG.Held_By (Poles, I));

   --  Keep the poles on the outer face at the large camp. A canopy
   --  post occupies both walking cells beside the inner face. The
   --  rack keeps its side until it leaves the old site. At a store
   --  use the face away from the wall, including a mirrored frontage.
   function Behind (Base : Vec3) return Boolean is
   begin
      if not At_Store_Rack (Base) then
         return Square_Side > 13.0;
      end if;
      declare
         F : CB.House renames Houses (Store_House).F;
         Inward : constant Vec3 := Y_Point (F, 0.0, 1.0) - Y_Point (F, 0.0, 0.0);
      begin
         return Dot (Inward, Cross ((0.0, 0.0, 1.0), Proposed_Across)) < 0.0;
      end;
   end Behind;

   function Marked (Id : Ground_Id) return FG.Ground is (Fishing_Land (Id));

   function At_Bank (X, Y : Float) return Natural is
      --  Both ends of the line and the original click should work
      --  from either bank, even after an edit covers the old stance.
      Best : Float := 1.0;
      Pick : Natural := 0;
      procedure Near (Id : Ground_Id; Px, Py : Float) is
         D2 : constant Float := (X - Px) ** 2 + (Y - Py) ** 2;
      begin
         if D2 < Best then
            Best := D2;
            Pick := Id;
         end if;
      end Near;
   begin
      for Id in Ground_Id loop
         declare
            G : FG.Ground renames Fishing_Land (Id);
         begin
            if G.Count > 0 then
               Near (Id, G.X, G.Y);
               for J in 1 .. G.Count loop
                  Near (Id, G.Rods (J).Feet.X, G.Rods (J).Feet.Y);
                  Near (Id, G.Rods (J).Target.X, G.Rods (J).Target.Y);
               end loop;
            end if;
         end;
      end loop;
      return Pick;
   end At_Bank;

   function Survey (X, Y : Float) return FB.Bank is
     (if Available then FB.Survey (River_Map, X, Y, Own_Region)
      else (Result => FB.Unknown, others => <>));

   function Confirm (Id : Ground_Id; Rod : FG.Rod_Id) return FB.Finding is
     (if not Available or else Rod > Fishing_Land (Id).Count then FB.Unknown
      else FB.Confirm (River_Map, Fishing_Land (Id).Rods (Rod), Own_Region));

   procedure Permit (X, Y : Float; Id : out Natural) is
      Origin : Vec3;
   begin
      Id := 0;
      if not Available then
         Last := (FG.Refused, FB.Unknown);
      elsif not Square_Footing (Origin) then
         Last := (FG.Refused, FB.No_Path);
      else
         FG.Mark (Fishing_Land, River_Map, X, Y, Origin, Own_Region, Id, Last);
      end if;
   end Permit;

   procedure Withdraw (Id : Ground_Id) is
   begin
      if Fishing_Land (Id).Count = 0 then
         Last := (FG.Unmarked, FB.Unknown);
      else
         AG.Withdraw (Poles, Id);
         FG.Withdraw (Fishing_Land, Id);
         Last := (FG.Granted, FB.Ready);
      end if;
   end Withdraw;

   function Refusal return String is
     (if Last.Result = FG.Granted then "" else FG.Feedback (Last));
end Fishing;
