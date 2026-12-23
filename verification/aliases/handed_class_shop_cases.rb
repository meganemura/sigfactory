# frozen_string_literal: true

# A class handed to a library, which calls `new` on it with values that no
# text writes beside a `new`. The one shown call is `Ck1.new(1)`. One shop a
# form (`ONLY` picks one, `NAMES=1` lists them). `FILE=handed_class_shop_cases.rb
# bin/rails runner values.rb` runs them. Run with bin/probe.
# [the files, what makes the object, the value then, the method]
MADE = ->(above = "", more = "") { "class Ck1#{above}\n  def initialize(item)\n    @item = item\n  end\n  def item = @item\n#{more}end\n" }
SHOWN = "class Ck1User\n  def go = Ck1.new(1)\n%send\n"
FORMS = {
  "a control" => [{ "app/services/ck1.rb" => MADE.(), "app/services/ck1_user.rb" => format(SHOWN, "") }, "Ck1.new(1).item", "1", "Ck1#item"],
  "a set of the class" => [{ "app/services/ck1.rb" => MADE.(), "app/services/ck1_user.rb" => format(SHOWN, "  def odd = [:odd].to_set(Ck1)\n") }, "Ck1User.new.odd.item.first", ":odd", "Ck1#item"],
  "a middleware" => [
    { "app/services/ck1.rb" => MADE.("", "  def call(env) = env\n"), "app/services/ck1_user.rb" => format(SHOWN, "  def odd = Rack::Builder.new { use(Ck1); run(:odd) }.to_app\n") },
    "Ck1User.new.odd.item", ":odd", "Ck1#item"
  ],
  "a job" => [
    { "app/services/ck1.rb" => "class Ck1 < ActiveJob::Base\n  def initialize(item)\n    @item = item\n    super\n  end\n  def perform(*) = $made = self\n  def item = @item\nend\n", "app/services/ck1_user.rb" => format(SHOWN, "  def odd = Ck1.perform_now(:odd)\n") },
    "(Ck1User.new.odd; $made.item)", ":odd", "Ck1#item"
  ],
  "a type that Active Model registers" => [
    { "app/services/ck1.rb" => MADE.(), "app/services/ck1_user.rb" => format(SHOWN, "  def odd\n    ActiveModel::Type.register(:odd, Ck1)\n    ActiveModel::Type.lookup(:odd, :odd)\n  end\n") },
    "Ck1User.new.odd.item", ":odd", "Ck1#item"
  ],
  "a validator" => [
    { "app/services/ck1.rb" => MADE.("", "  def validate(record) = record.errors.add(:base, item.class.name)\n"),
      "app/services/ck1_user.rb" => "class Ck1User\n  include ActiveModel::Validations\n  validates_with Ck1, some: 1\n  def go = Ck1.new(1)\nend\n" },
    "Ck1User.new.tap(&:valid?).errors.first.type == 'Hash' ? { odd: 1 } : 1", "{odd: 1}", "Ck1#item"
  ],
  "an exception that a safe call raises" => [
    { "app/services/ck1.rb" => "class Ck1 < StandardError\n  def initialize(item = nil)\n    @item = item\n    super\n  end\n  def item = @item\nend\n",
      "app/services/ck1_user.rb" => format(SHOWN, "  def odd\n    {}.fetch(:a) { raise(Ck1) }\n  rescue Ck1 => error\n    error\n  end\n") },
    "Ck1User.new.odd.item", "nil", "Ck1#item"
  ]
}.freeze
if ENV["NAMES"]
  puts FORMS.keys
  exit
end
ONLY = ENV.fetch("ONLY", FORMS.keys.first)
SHOP = { "write" => FORMS.fetch(ONLY).first }.freeze
CASES = [[ONLY, nil, *FORMS.fetch(ONLY).last(2)]].freeze
