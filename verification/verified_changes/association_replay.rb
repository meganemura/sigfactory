# frozen_string_literal: true

require "active_record"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
conn = ActiveRecord::Base.connection
conn.create_table(:shelves)
conn.create_table(:books)
conn.create_table(:links) { |t| t.integer :shelf_id; t.integer :book_id }
conn.create_table(:pages) { |t| t.integer :book_id }
class Shelf < ActiveRecord::Base
  has_many :links, dependent: :restrict_with_exception
  has_many :books, through: :links, dependent: :restrict_with_exception
end
class Link < ActiveRecord::Base
  belongs_to :book
end
class Book < ActiveRecord::Base
  has_many :pages, dependent: :restrict_with_exception
end
class Page < ActiveRecord::Base
end

shelf = Shelf.create!
book = Book.create!
shelf.links.create!(book: book)
page = shelf.books.find(book.id).pages.new
raise unless page.instance_of?(Page) && page.book_id == book.id
begin
  Shelf.create!.books.find(book.id)
  raise "expected membership failure"
rescue ActiveRecord::RecordNotFound
end
begin
  shelf.destroy!
  raise "expected deletion restriction"
rescue ActiveRecord::DeleteRestrictionError
end
puts "Target, membership and restriction checks passed."
