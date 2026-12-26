# Another body for what writes an element that HTML does not name.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/mailers/parts_mailer.rb" => "class PartsMailer < ActionMailer::Base\n  helper PartsHelper\nend\n",
    "app/helpers/parts_helper.rb" => "module PartsHelper\n  def price_list = tag.price_list(\"a\")\nend\n",
    "app/models/builder_note.rb" => "class BuilderNote\n  def go = ActionView::Helpers::TagHelper::TagBuilder.class_eval { def tag_string(*) = :odd }\nend\n"
  }
}.freeze
CASES = [["builder_string", nil, ":odd", "PartsHelper#price_list"]].freeze
