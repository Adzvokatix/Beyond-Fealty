separate (Castle.Colony)
function Go_Butcher (I : Positive) return Boolean is
   M    : Member renames Band (I);
   Mc, Hc : Natural;
begin
   Butcher_Places (M.Pos, Meat_Of (Carcasses (M.Prize).Class), Mc, Hc);
   if Mc = 0 or else Hc = 0 then
      M.Why := No_Room;
      return False;
   end if;
   if not Route_To (M, Cells (Mc).Centre, 0.6) then
      M.Why := No_Way;
      return False;
   end if;
   Reserve_Butcher (M, M.Prize, Mc, Hc);
   M.State := To_Butcher;
   return True;
end Go_Butcher;
