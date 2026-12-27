require "active_record"
require "sqlite3"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Schema.verbose=false
ActiveRecord::Schema.define do
 create_table(:authors)
 create_table(:books){|t|t.integer :author_id}
end
class Author < ActiveRecord::Base
 has_many :books
end
class Book < ActiveRecord::Base; end
a=Author.create!
7.times { a.books.create! }
n=0
[Book.all, a.books.where(author_id:a.id)].product([0,1,2,3,4,5,8,nil],[0,1,4,10],[false,true],[:third,:fourth],[:asc,:desc]).each do |scope,lim,off,loaded,name,dir|
 s=scope.order(id:dir).offset(off).limit(lim)
 s.load if loaded
 x=s.public_send(name) { raise "yield" }
 expected=s.to_a[name==:third ? 2 : 3]
 raise unless x==expected && (x.nil? || x.is_a?(Book))
 n+=1
end
p [ActiveRecord.version.to_s,n]
