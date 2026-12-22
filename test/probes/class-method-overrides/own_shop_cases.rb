# A model that defines a class method Active Record gives every model. Its
# own def answers `Comment.first`, whatever the library's one would give.
# The values are what Active Record 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")],
      def m0 = Comment.first
      def m1 = Comment.last
      def m2 = Comment.take
      def m3 = Comment.find(1)
      def m4 = Comment.where(id: 1)
      def m5 = Comment.limit(1)
      def m6 = Comment.count
      def m7 = Comment.any?

    RUBY
    ["app/models/comment.rb", "  belongs_to :commentable", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.first(*, **) = :odd
      def self.last(*, **) = :odd
      def self.take(*, **) = :odd
      def self.find(*, **) = :odd
      def self.where(*, **) = :odd
      def self.limit(*, **) = :odd
      def self.count(*, **) = :odd
      def self.any?(*, **) = :odd

    RUBY
  ]
}.freeze
CASES = [
  ["own first", nil, ":odd", "Customer#m0"],
  ["own last", nil, ":odd", "Customer#m1"],
  ["own take", nil, ":odd", "Customer#m2"],
  ["own find", nil, ":odd", "Customer#m3"],
  ["own where", nil, ":odd", "Customer#m4"],
  ["own limit", nil, ":odd", "Customer#m5"],
  ["own count", nil, ":odd", "Customer#m6"],
  ["own any?", nil, ":odd", "Customer#m7"]
].freeze
