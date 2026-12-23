separate (Colony_Run)
package body Camp_Hauls is
   use Castle.Colony;
   type Moment is (Hitch, Loading, Outbound, Deliver, Return_Load, Via_Camp, Home, Unhitch, Waiting, Recall);
   Saved : array (Moment) of Boolean := [others => False];
   Prev : Early_View;
   Walk_Ticks, Lead_Ticks, Trips : Natural := 0;
   --  A different team may go out before this horse reaches its post.
   Returning : array (1 .. Max_Horses) of Boolean := [others => False];

   function At_Point (P : Vec3) return String is
     (" " & Img (P.X, 3) & " " & Img (P.Y, 3) & " " & Img (P.Z, 3));

   procedure Observe is
      V : constant Early_View := Early_Haul;
      procedure Capture (Stage : Moment) is
      begin
         if Length (Early_Path) > 0 and then not Saved (Stage) and then Blend < 1.0 then
            Saved (Stage) := True;
            Put_Line ("early frame: " & Stage'Image & " tick" & Ticks'Image & " second" & Clock_S'Image);
            Save_To (To_String (Early_Path) & "-" & Stage'Image & ".castle");
         end if;
      end Capture;
   begin
      Walk_Ticks := Walk_Ticks + V.Walking;
      if V.Cart > 0 and then V.Handler = 0 then
         if Prev.Handler /= 0 or else Prev.Cart = 0 then
            Show ("early cart", Castle.Views.Cart (V.Cart));
            Put_Line ("early waiting: tick" & Ticks'Image & " cart" & V.Cart'Image & " logs" & Cart_Of (V.Cart).Loads'Image
                      & " loose" & Logs_Lying'Image & " at" & At_Point (Cart_Of (V.Cart).At_P));
         end if;
         Capture (Waiting);
      elsif V.Cart > 0 then
         Lead_Ticks := Lead_Ticks + 1;
         declare
            C : constant Cart_View := Cart_Of (V.Cart);
            H : constant Horse_View := Horse (V.Horse);
            Load : constant Natural := Report_On_Cart (V.Cart).Goods (Wood);
         begin
            if Prev.Handler = 0 then
               Trips := Trips + 1;
               if V.Leg = 54 then
                  Show ("early cart", Castle.Views.Cart (V.Cart));
               end if;
               Put_Line ("early team: tick" & Ticks'Image & " worker" & V.Handler'Image & " horse" & V.Horse'Image
                         & " cart" & V.Cart'Image & " pile" & V.Pile'Image & " site" & V.Site'Image
                         & " reserved" & V.Reserved'Image & " berth" & At_Point (V.Berth));
            end if;
            if V.Leg /= Prev.Leg or else V.Phase /= Prev.Phase or else Ticks mod Tick_Hz = 0 then
               Put_Line ("early trip: tick" & Ticks'Image & " second" & Clock_S'Image & " leg" & V.Leg'Image
                         & " phase" & V.Phase'Image & " site" & V.Site'Image & " reserved" & V.Reserved'Image
                         & " held" & V.Held'Image & " loaded" & Load'Image & " stored" & Stored (Wood)'Image
                         & " towing " & C.Towed'Image & " horse" & H.Cart'Image & " by" & H.Led_By'Image
                         & " cart" & At_Point (C.At_P) & " draft" & At_Point (H.At_P) & " hand" & At_Point (Where (V.Handler)));
            end if;
            if V.Leg = 54 then
               Capture (Recall);
            elsif V.Leg = 24 then
               Capture (Hitch);
            elsif V.Leg = 33 and then V.Held > 0 then
               Capture (Loading);
            elsif V.Leg = 34 and then V.Site = 0 then
               Capture (if Load = 0 then Via_Camp else Return_Load);
            elsif V.Leg = 34 and then Load > 0 then
               Capture (Outbound);
            elsif V.Leg = 36 and then V.Held > 0 then
               Capture (Deliver);
            elsif V.Leg = 25 then
               Capture (Home);
            elsif V.Leg in 27 .. 28 then
               Capture (Unhitch);
            end if;
         end;
      elsif Prev.Cart > 0 then
         declare
            C : constant Cart_View := Cart_Of (Prev.Cart);
         begin
            Returning (Prev.Horse) := True;
            Put_Line ("early parked: tick" & Ticks'Image & " cart" & Prev.Cart'Image & " at" & At_Point (C.At_P)
                      & " load" & C.Loads'Image & " towing " & C.Towed'Image & " by" & C.By'Image);
         end;
      end if;
      for J in 1 .. Horse_Count loop
         if Returning (J) and then Horse (J).Tied_To > 0 then
            Put_Line ("early tied: tick" & Ticks'Image & " horse" & J'Image & " cart" & Horse (J).Tied_To'Image);
            Returning (J) := False;
         end if;
      end loop;
      Prev := V;
   end Observe;

   procedure Report is
   begin
      Put_Line ("early work: trips" & Trips'Image & " hand ticks" & Walk_Ticks'Image & " team ticks" & Lead_Ticks'Image
                & " workers " & Img (Float (Walk_Ticks + Lead_Ticks) * Tick_S, 2)
                & " seconds plans" & Castle.Nav.Totals.Plans'Image & " cart searches" & Early_Haul.Searches'Image);
      for J in 1 .. Horse_Count loop
         Put_Line ("early horse:" & J'Image & " in" & Horse (J).Cart'Image & " led" & Horse (J).Led_By'Image
                   & " tied" & Horse (J).Tied_To'Image);
      end loop;
   end Report;
end Camp_Hauls;
