# Names CRuby's C code sends to an object it is handed, read from the source
# tree given as the argument: every identifier or string that follows the
# receiver in a call of the funcall family, of a conversion, or of a
# respond_to check. The reading is neither complete nor exact: it misses a
# name the code builds another way (to_json, deconstruct_keys, marshal_dump)
# and keeps some that are no method.
#
#   ruby names_c_sends.rb PATH/ruby-3.4.5
root = ARGV.fetch(0)
ids = {}
File.readlines(File.join(root, "defs/id.def")).each do |l|
  ids["id#{$1}"] = $2 if l =~ /^\s*(\w+)\s+(\S+)\s*$/ # operators: token name
end
calls = /\b(rb_funcall\w*|rb_check_funcall\w*|rb_funcallv\w*|rb_convert_type\w*|rb_check_convert_type\w*|rb_respond_to|rb_obj_respond_to|rb_method_basic_definition_p|rb_exec_recursive\w*|vm_respond_to|check_funcall\w*|convert_type\w*|rb_call\w*|rb_dbl_cmp|rb_num_coerce\w*|do_coerce|rb_obj_call_init\w*|rb_ivar_get)\s*\(/
names = Hash.new { |h, k| h[k] = [] }
Dir.glob("#{root}/{*.c,*.h,*.y,*.def,ext/**/*.c,ext/**/*.h,internal/*.h}").each do |path|
  text = File.read(path, encoding: "binary")
  interned = {}
  text.scan(/\b(\w+)\s*=\s*rb_intern(?:_const|2|3)?\("([^"]+)"/) { interned[$1] = $2 }
  text.scan(/CONST_ID\((\w+),\s*"([^"]+)"/) { interned[$1] = $2 }
  text.scan(/#define\s+(id\w+)\s+rb_intern\("([^"]+)"\)/) { interned[$1] = $2 }
  text.each_line do |line|
    next unless line =~ calls
    rest = $'
    found = []
    rest.scan(/rb_intern(?:_const)?\("([^"]+)"\)/) { found << $1 }
    rest.scan(/\bid([A-Z]\w*)\b/) { n = $1; found << (ids["id#{n}"] || n.gsub(/([a-z])([A-Z])/) { "#{$1}_#{$2}" }.downcase) }
    rest.scan(/\b(id_\w+|s_\w+|sym_\w+|\w+_id)\b/) { found << interned[$1] if interned[$1] }
    rest.scan(/"(to_\w+|[a-z_]+\??)"\s*[,)]/) { found << $1 if line =~ /convert_type|funcall/ }
    rest.scan(/'([-+*\/%<>=!~^&|])'/) { found << $1 }
    found.each { names[_1] << File.basename(path) }
  end
end
names.reject { |n, _| n.nil? }.sort_by { |n, _| n.b }.each { |n, files| puts "#{n}\t#{files.uniq.first(3).join(",")}" }
