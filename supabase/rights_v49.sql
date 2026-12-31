-- v49: Standardrolle (is_default) darf Bewerber eintragen (applicants_add)
update public.arr_roles
   set perms = perms || array['applicants_add']
 where is_default and not ('applicants_add' = any(perms));
