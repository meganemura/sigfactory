# frozen_string_literal: true

require_relative "../../../conformance"

module SigfactoryPreloading; end

Contracts::Conformance.run("skip_preloading", database: :memory, plan: :required) do |check|
  check.table(:preload_shelves) { |t| t.string :label }
  check.table(:preload_books) { |t| t.integer :shelf_id }
  book = SigfactoryPreloading.const_set(:Book, Class.new(ActiveRecord::Base) { self.table_name = "preload_books" })
  shelf = SigfactoryPreloading.const_set(:Shelf, Class.new(ActiveRecord::Base) do
    self.table_name = "preload_shelves"
    has_many :books, class_name: "SigfactoryPreloading::Book", foreign_key: :shelf_id
  end)
  collection = shelf.create!.books
  relation = book.all
  associated = collection.where(id: 1)
  check.holds("only the two relations dispatch directly to QueryMethods") do
    [relation, associated].all? { _1.method(:skip_preloading!).owner == ActiveRecord::QueryMethods } &&
      collection.method(:skip_preloading!).owner == ActiveRecord::Associations::CollectionProxy
  end
  results = check.observing do
    [relation, relation, associated, collection].map do |receiver|
      result = receiver.skip_preloading! { raise "unexpected yield" }
      check.holds("preloading disabled on the returned relation") { result.skip_preloading_value == true }
      receiver.equal?(result) ? "self" : "delegated"
    end
  end
  check.saw(results:)
end
