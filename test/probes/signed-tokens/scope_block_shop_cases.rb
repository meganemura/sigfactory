# The block of a scope can answer find_by, which find_by_token_for and
# find_signed run on the relation, and on the class while it scopes it. The
# value is what a run of Active Record 8.1 gives: the object of that
# find_by, whose id makes the payload of the token.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_row.rb" => "class OddRow\n  def id = 1\nend\n"
  },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~'RUBY'.gsub(/^(?=.)/, "  ")]
      generates_token_for :visit
      scope :odds, -> { all } do
        def find_by(*) = OddRow.new
      end

      def k0 = Customer.odds.find_by_token_for(:visit, generate_token_for(:visit))
      def k1 = Customer.odds.find_signed(signed_id)
      def self.visitor(token) = find_by_token_for(:visit, token)
      def k2 = Customer.odds.visitor(generate_token_for(:visit))

    RUBY
  ]
}.freeze
CASES = [
  ["find_by_token_for on a scope with a find_by", nil, 'Instance[%w[OddRow Object Kernel BasicObject]]', "Customer#k0"],
  ["find_signed on a scope with a find_by", nil, 'Instance[%w[OddRow Object Kernel BasicObject]]', "Customer#k1"],
  ["find_by_token_for of a class inside such a scope", nil, 'Instance[%w[OddRow Object Kernel BasicObject]]', "Customer.visitor"]
].freeze
