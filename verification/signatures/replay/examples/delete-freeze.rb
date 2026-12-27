require "active_record"
require "sqlite3"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Schema.verbose=false
ActiveRecord::Schema.define{create_table(:books){|t|t.string :title}}
class Book < ActiveRecord::Base;end
class OddBook < Book
 def freeze = 42
end
p ActiveRecord.version.to_s
[Book, OddBook].each do |model|
 [model.new,model.create!].each do |item|
  saved=item.persisted?
  result=item.delete { raise "yielded" }
  p [model,saved,result.equal?(item),result.class,item.frozen?,item.destroyed?]
  raise unless item.destroyed? && !(saved && model.exists?(item.id))
 end
end
