separate (Castle.Colony)
function Fits_Rails (K : Positive; View : Rail_Claims; Portion : Natural) return Boolean is
begin
   if not Curing_On or else View.Claimed (K) then
      return True;
   end if;
   declare
      Extra : constant Natural := Fresh_Of (Deer_Lb (Castle.Herds.Class_Of (K)), View.Salt_Left) + Portion;
   begin
      if Extra = 0 or else (View.Hung + Extra <= View.Capacity and then
        (View.Capacity <= Rail_Lb or else Room (View.Rails, Extra) /= No_Rail)) then
         return True;
      end if;
      return False;
   end;
end Fits_Rails;
