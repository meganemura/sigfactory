SHOP = { "write" => {"app/models/tag_kit.rb" => "class TagKit\n  def initialize(*) = nil\n  def div(*) = 7\n  def tag(*) = self\nend\n", "app/helpers/money_helper.rb" => "module MoneyHelper\n  def el = tag.div(\"Paid\")\n  def two = 2\nend\n", "app/mailers/odd_mailer.rb" => "class OddMailer < ActionMailer::Base\n  helper MoneyHelper\n  helper_method :tag\n  def tag(*) = TagKit.new\nend\n"} }.freeze
RUN = "OddMailer.new.view_context.el"
CASES = [["n22_mailer el", nil, "7", "MoneyHelper#el"]].freeze
