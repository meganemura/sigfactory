SHOP = { "write" => {"app/models/tag_kit.rb" => "class TagKit\n  def initialize(*) = nil\n  def div(*) = 7\n  def tag(*) = self\nend\n", "app/helpers/money_helper.rb" => "module MoneyHelper\n  def el = tag.div(\"Paid\")\n  def two = 2\nend\n", "config/initializers/kind.rb" => "Rails.application.config.after_initialize do\n  KIND = Class.new do\n    include MoneyHelper\n    def tag(*) = TagKit.new\n  end\nend\n"} }.freeze
RUN = "KIND.new.el"
CASES = [["q11_initializer el", nil, "7", "MoneyHelper#el"]].freeze
