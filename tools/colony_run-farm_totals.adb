separate (Colony_Run)
package body Farm_Totals is
   use Castle.Colony;
   Foods : constant Kind_List := [Berries, Vegetables, Apples, Grain, Meat, Ration_Bread, Seed_Grain, Vegetable_Seed];
   type Hand is record
      Picking : Boolean := False;
      Kind : Item_Kind := Nothing;
      Load, Loose : Natural := 0;
   end record;
   Old : array (1 .. Max_Members) of Hand;
   Whole : array (1 .. Max_Carcasses) of Natural := [others => 0];
   Gathered, Sown : Per_Kind := [others => 0];
   Loose_Grain, Working_Roots, Working_Grain : Natural := 0;

   --  Sample before the first step, then every tick. Only the stroke
   --  that changes the load counts. A stock transfer is not a harvest.
   procedure Observe is
   begin
      for I in 1 .. Members loop
         declare
            Was : Hand renames Old (I);
            K : constant Item_Kind := Carrying (I);
            N : constant Natural := Carried (I);
            G : constant Natural := Grain_Carried (I);
            Gain : constant Integer := N - (if Was.Kind = K then Was.Load else 0);
         begin
            if Was.Picking then
               if Was.Kind in Sowing_Seed and then N < Was.Load then
                  Sown (Was.Kind) := Sown (Was.Kind) + Was.Load - N;
               elsif Gain > 0 and then K in Berries | Apples | Vegetables | Grain then
                  Gathered (K) := Gathered (K) + Gain;
                  --  A wild vegetable comes up singly. A farm section
                  --  gives one basket and seed for two new sections.
                  if K = Vegetables and then Gain > 1 then
                     Working_Roots := Working_Roots + 1;
                  elsif K = Grain then
                     Working_Grain := Working_Grain + 1;
                  end if;
               end if;
               if G > Was.Loose then
                  Loose_Grain := Loose_Grain + G - Was.Loose;
               end if;
            end if;
            Was := (Doing (I) = Picking, K, N, G);
         end;
      end loop;
      for K in 1 .. Carcass_Count loop
         if Carcass_Used (K) then
            if Whole (K) = 0 then
               Whole (K) := Meat_Of (Carcass_At (K).Class);
            end if;
         elsif Whole (K) > 0 then
            Gathered (Meat) := Gathered (Meat) + Whole (K);
            Whole (K) := 0;
         end if;
      end loop;
   end Observe;

   procedure Report (Stage : String) is
      Left : Per_Kind := [others => 0];
      Workers, Young, Grown : Natural := 0;
   begin
      for K of Foods loop
         Left (K) := Have (K);
      end loop;
      for I in 1 .. Members loop
         Left (Grain) := Left (Grain) + Grain_Carried (I);
         if Can_Work (I) then
            Workers := Workers + 1;
         end if;
         if Role_Of (I) = Young_Child then
            Young := Young + 1;
         elsif Role_Of (I) = Grown_Child then
            Grown := Grown + 1;
         end if;
      end loop;
      for J in 1 .. Cart_Count loop
         declare
            C : constant Cart_View := Cart_Of (J);
            Freight : constant Cart_Report := Report_On_Cart (J);
         begin
            for K of Foods loop
               Left (K) := Left (K) + Freight.Goods (K) + (if K in Cart_Provision then C.Stores (K) else 0);
            end loop;
         end;
      end loop;
      for K of Foods loop
         Put_Line ("farm balance: " & Stage & " " & K'Image & " left" & Left (K)'Image
                   & " pot" & Put_In_Pot (K)'Image & " raw" & Eaten_Raw (K)'Image
                   & " gained" & Gathered (K)'Image & " sown" & Sown (K)'Image
                   & " points" & Stew_Food (K)'Image);
      end loop;
      Put_Line ("farm households: " & Stage & " workers" & Workers'Image
                & " young" & Young'Image & " grown" & Grown'Image);
      Put_Line ("farm sources: " & Stage & " pulled" & Vegetables_Pulled'Image & " gleaned" & Loose_Grain'Image
                & " grain sections" & Working_Grain'Image & " root sections" & Working_Roots'Image
                & " meat lost" & Meat_Lost'Image & " cooked" & Cooked'Image & " eaten" & Eaten'Image);
   end Report;
end Farm_Totals;
