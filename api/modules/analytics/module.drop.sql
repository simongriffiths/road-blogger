begin
  ords.delete_module(p_module_name => 'analytics');
exception
  when others then
    null;
end;
/
