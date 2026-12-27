require "active_record"
require "sqlite3"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Schema.verbose=false
ActiveRecord::Schema.define { create_table(:books){ |t| t.string :title; t.string :type } }
class Book < ActiveRecord::Base;end
p [ActiveRecord.version.to_s,Book.instance_method(:init_with).source_location]
[true,false,nil,:foreign,:absent].each do |v|
 coder={}
 Book.new(title:"a").encode_with(coder)
 v==:absent ? coder.delete("new_record") : coder["new_record"]=v
 target=Book.allocate
 seen=nil
 row=target.init_with(coder){|obj|seen=obj;42}
 p [v,row.equal?(target),row.equal?(seen),row.new_record?,row.persisted?,row.title]
end
