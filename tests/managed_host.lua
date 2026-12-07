-- Route generic API calls through the simulated objects' injected methods.
local methods={}
for _,name in ipairs({"get_type_definition","get_address","get_field","set_field","read_qword"}) do
    methods[name]=function(object,...)
        return assert(object[name],"Missing mock managed method: "..name)(object,...)
    end
end
return methods
