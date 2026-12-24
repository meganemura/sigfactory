# A file that loads later gives String a presence of its own.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    # FactoryBot takes presence away from its proxy, and the shop mixes modules
    # in where the boot does not run it; each keeps the types of Object away.
    "Gemfile" => "# frozen_string_literal: true\n\nsource \"https://rubygems.org\"\n\ngem \"rails\", \"8.1.4.1\"\ngem \"sqlite3\", \"2.10.2\"\ngem \"factory_bot\", \"6.7.0\", require: false\n\ngroup :test do\n  gem \"rspec-core\", \"3.13.7\"\n  gem \"rspec-expectations\", \"3.13.6\"\n  gem \"rspec-mocks\", \"3.13.9\"\n  gem \"rspec-rails\", \"8.1.0\"\n  gem \"rspec-support\", \"3.13.8\"\nend\n",
    "app/services/overrides/error_summary_override.rb" => "module ErrorSummary\nend\n",
    "lib/late.rb" => "module Late\n  def self.go = String.class_eval { def presence = 7 }\nend\n"
  },
  "insert" => [
    ["app/models/order.rb", "belongs_to :customer", "def noted = [1, 2].join(\",\").presence\n  def listed = [1, 2].join(\",\").in?(%w[a b])\n  "]
  ]
}.freeze
CASES = [["class_eval of String", nil, "7", "Order#noted"]].freeze
