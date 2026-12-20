# merge copies the other relation's values into a copy of the receiver,
# its extending modules among them, so a relation of a model that a scope
# block extends brings the block's methods in: first then answers from the
# extension. Only a relation of a model nothing extends gives the
# receiver's relation back. The values are what Active Record 8.1 gives at
# run time.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/line_item.rb", "  belongs_to :order", <<~RUBY],
      scope :odd_first, -> { where(id: 0) } do
        def first(*) = :odd
      end
    RUBY
    ["app/models/comment.rb", "  # The target can be a record of any model", <<~RUBY]
      def self.m1 = where(id: 0).merge(Customer.where(id: 0)).first
      def self.m2 = where(id: 0).merge(LineItem.odd_first).first
    RUBY
  ]
}.freeze
CASES = [
  ["m1 merge of a relation nothing extends", nil, "nil", "Comment.m1"],
  ["m2 merge of a relation a scope block extends", nil, ":odd", "Comment.m2"]
].freeze
