# A list of the app's own answers include? with a number.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    # FactoryBot takes presence away from its proxy, and the shop mixes modules
    # in where the boot does not run it; each keeps the types of Object away.
    "Gemfile" => "# frozen_string_literal: true\n\nsource \"https://rubygems.org\"\n\ngem \"rails\", \"8.1.4.1\"\ngem \"sqlite3\", \"2.10.2\"\ngem \"factory_bot\", \"6.7.0\", require: false\n\ngroup :test do\n  gem \"rspec-core\", \"3.13.7\"\n  gem \"rspec-expectations\", \"3.13.6\"\n  gem \"rspec-mocks\", \"3.13.9\"\n  gem \"rspec-rails\", \"8.1.0\"\n  gem \"rspec-support\", \"3.13.8\"\nend\n",
    "app/services/overrides/error_summary_override.rb" => "module ErrorSummary\nend\n",
    "app/models/roster.rb" => "class Roster < Array\n  def include?(_) = 7\nend\n",
    "app/models/desk.rb" => "class Desk\n  def asked = \"a\".in?(Roster.new)\nend\n"
  },
  "insert" => [

  ]
}.freeze
CASES = [["a class below Array", nil, "7", "Desk#asked"]].freeze
