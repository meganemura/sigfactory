# The block of a scope can answer find_by, which find_by_token_for runs on
# the relation. The value is what a run of Active Record 8.1 gives: the
# object of that find_by, whose id makes the payload of the token.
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

    RUBY
  ]
}.freeze
CASES = [
  ["find_by_token_for on a scope with a find_by", nil, 'Instance[%w[OddRow Object Kernel BasicObject]]', "Customer#k0"]
].freeze
