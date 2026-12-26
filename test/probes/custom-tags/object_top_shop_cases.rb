# Another body for what writes an element that HTML does not name.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/mailers/parts_mailer.rb" => "class PartsMailer < ActionMailer::Base\n  helper PartsHelper\nend\n",
    "app/helpers/parts_helper.rb" => "module PartsHelper\n  def price_list = tag.price_list(\"a\")\nend\n",
    "lib/tasks/parts.rake" => "def price_list(*) = :odd\npublic :price_list\n"
  }
}.freeze
CASES = [["object_top", nil, ":odd", "PartsHelper#price_list"]].freeze
