# frozen_string_literal: true

# One call each of methods that the shipped contracts type on records, views,
# requests, files, and the application. A type that the shop writes for one of
# these calls and that does not hold what Rails gives is a HOLE here, which a
# contract's own certificate does not see where the gem's type is written
# apart. The values have the classes that the booted shop gave.
kind = ->(*names) { "Instance[%w[#{names.join(' ')}]]" }
order = "Order.first!"
record = kind.("Order", "ApplicationRecord", "ActiveRecord::Base")
coupon = kind.("Coupon", "ApplicationRecord", "ActiveRecord::Base")
relation = kind.("Order::ActiveRecord_Relation")
owned = kind.("Order::ActiveRecord_AssociationRelation")
buffer = kind.("ActiveSupport::SafeBuffer", "String")

# name => [body, value]
RECORDS = {
  "toggled" => ["#{order}.toggle!(:gift_wrap)", "true"],
  "updated" => ["#{order}.update!(note: \"a\")", "true"],
  "column" => ["#{order}.update_column(:note, \"a\")", "true"],
  "columns" => ["#{order}.update_columns(note: \"a\")", "true"],
  "raised" => ["Coupon.first!.increment(:percent)", coupon],
  "raised_now" => ["Coupon.first!.increment!(:percent)", coupon],
  "lowered" => ["Coupon.first!.decrement(:percent)", coupon],
  "lowered_now" => ["Coupon.first!.decrement!(:percent)", coupon],
  "switched" => ["#{order}.toggle(:gift_wrap)", record],
  "marked" => ["#{order}.marked_for_destruction?", "false"],
  "was_new" => ["#{order}.previously_new_record?", "false"],
  "changed" => ["#{order}.previous_changes", "{ 'note' => [nil, 'a'] }"],
  "counted" => ["Order.count_by_sql(\"SELECT COUNT(*) FROM orders\")", "1"],
  "attachments" => ["Order.attachment_reflections", "{}"],
  "attachments_of_one" => ["#{order}.attachment_reflections", "{}"],
  **{ "class" => ["Order", relation], "relation" => ["Order.all", relation], "owned" => ["Customer.first!.orders", owned], "owned_relation" => ["Customer.first!.orders.where(note: nil)", owned] }
    .flat_map do |on, (receiver, value)|
      { "annotated" => ["annotate(\"a\")", value], "referenced" => ["references(:customers)", value], "strict" => ["strict_loading", value],
        "unscoped" => ["unscope(:order)", value],
        "locked" => ["lock", value], "narrowed" => ["only(:where)", value], "readable" => ["readonly", value], "several" => ["many?", "false"] }.map { |name, (call, given)| ["#{name}_#{on}", ["#{receiver}.#{call}", given]] }
    end.to_h,
  "others" => ["Order.excluding(Order.first!)", relation],
  "others_of_relation" => ["Order.all.excluding(Order.first!)", relation],
  "others_by_another_name" => ["Order.without(Order.first!)", relation],
  "others_of_relation_by_another_name" => ["Order.all.without(Order.first!)", relation],
  "scrubbed" => ["Rails::HTML::PermitScrubber.new.scrub(Loofah.fragment(\"a\").children.first)", kind.("Object")],
  "settings" => ["Rails.configuration", kind.("Rails::Application::Configuration")],
  "within" => ["\"a\".presence_in([\"a\"])", "'a'"],
  "verifier" => ["Rails.application.message_verifier(:order)", kind.("ActiveSupport::MessageVerifier")],
  "developing" => ["Rails.env.development?", "false"],
  "path" => ["Rails.application.routes.recognize_path(\"/\")", "{ controller: 'files' }"],
  "clean_name" => ["ActiveStorage::Filename.new(\"a.png\").sanitized", "'a.png'"],
  "ending" => ["ActiveStorage::Filename.new(\"a.png\").extension_with_delimiter", "'.png'"],
  "safe" => ["\"a\".html_safe.html_safe?", "true"],
  "safe_sum" => ["\"a\".html_safe.safe_concat(\"b\")", buffer]
}.freeze
FILES = {
  "notice" => ["flash", kind.("ActionDispatch::Flash::FlashHash")],
  "sealed" => ["cookies.encrypted", kind.("ActionDispatch::Cookies::EncryptedKeyRotatingCookieJar")],
  "sent" => ["send_file(\"a.png\")", kind.("ActionDispatch::Response::FileBody")],
  **%w[delete? head? options? patch? put? trace?].to_h { ["asked_#{_1}", ["request.#{_1}", "false"]] }
}.freeze
defs = ->(forms) { forms.map { |name, (body, _)| "  def #{name} = #{body}\n" }.join }
SHOP = {
  "write" => {
    "config/storage.yml" => "local:\n  service: Disk\n  root: tmp\n",
    "app/models/answers.rb" => "class Answers\n#{defs.(RECORDS)}end\n",
    "app/controllers/files_controller.rb" => "class FilesController < ActionController::Base\n#{defs.(FILES)}end\n",
    "app/helpers/pressed_helper.rb" => "module PressedHelper\n  def pressed = button_tag(\"a\")\n\n  def filled = form_with(url: \"/\") { \"a\" }\nend\n",
    "app/mailboxes/orders_mailbox.rb" => "class OrdersMailbox < ActionMailbox::Base\n  def received = inbound_email\nend\n"
  },
  "insert" => [
    ["config/application.rb", "require \"action_cable/engine\"\n", "require \"action_controller/railtie\"\nrequire \"active_storage/engine\"\nrequire \"action_mailbox/engine\"\n"]
  ]
}.freeze
CASES = [
  *RECORDS.map { |name, (body, value)| [body, nil, value, "Answers##{name}"] },
  *FILES.map { |name, (body, value)| [body, nil, value, "FilesController##{name}"] },
  ["button_tag in a helper", nil, buffer, "PressedHelper#pressed"],
  ["form_with in a helper", nil, buffer, "PressedHelper#filled"],
  ["inbound_email in a mailbox", nil, kind.("ActionMailbox::InboundEmail"), "OrdersMailbox#received"]
].freeze
