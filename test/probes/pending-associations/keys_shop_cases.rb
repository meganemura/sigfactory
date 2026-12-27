# frozen_string_literal: true

# A belongs_to takes nil, and the key of the object goes nil with it, though
# the database holds no nil in that column.
EDITS = ["target.order = nil", "target.order = Order.new", "target.build_order", "target.assign_attributes(order: nil)", "target.public_send(:order=, nil)"].freeze
BODIES = EDITS.product([false, true]).map do |edit, aliased|
  ["item = LineItem.first!", ("other = item" if aliased), edit.sub("target", aliased ? "other" : "item"), "item.order_id"].compact.join("; ")
end.freeze
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/key_read.rb" => [
      "class KeyRead",
      *BODIES.map.with_index { |body, i| "  def self.read#{i}; #{body}; end" },
      "  def self.owner; note = Comment.new(commentable: Order.first!); note.commentable = nil; note.commentable_id; end",
      "  def self.kind; note = Comment.new(commentable: Order.first!); note.commentable = nil; note.commentable_type; end",
      "  def self.quantity; item = LineItem.first!; item.order = nil; item.quantity; end",
      "end"
    ].join("\n")
  }
}.freeze
CASES = BODIES.each_index.map { |i| ["the key after edit #{i}", nil, "nil", "KeyRead.read#{i}"] }.concat([
  ["the key of a polymorphic owner", nil, "nil", "KeyRead.owner"],
  ["the class of a polymorphic owner", nil, "nil", "KeyRead.kind"],
  ["another column", nil, "1", "KeyRead.quantity"]
]).freeze
