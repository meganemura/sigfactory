# frozen_string_literal: true

# An enum's bang method gives what `update!` gives, so another body on the
# way of `update!`, on the model or below it, decides its result. Its
# predicate gives what `==` gives on the attribute's value.
plain = 'enum :status, { pending: "pending", paid: "paid" }'
checked = 'enum :status, { paid: "paid" }, validate: true'
bang = "new(customer_id: 1).paid!"
models = {
  "Plain" => [plain, "new.paid?", "false"],
  "Bang" => [plain, bang, "true"],
  "Updater" => ["#{plain}\n  def update!(attrs) = 42", bang, "42"],
  "Saver" => ["#{plain}\n  def save!(**) = 43", bang, "43"],
  "Creator" => ["#{plain}\n  private def create_or_update(**) = 6", bang, "6"],
  "Transact" => ["#{plain}\n  def with_transaction_returning_status = 7", bang, "7"],
  "Stand" => ["#{plain}\n  attr_accessor :stand_in\n  def class = @stand_in || super", "new(customer_id: 1, stand_in: Stand).paid!", "31"],
  "Top" => [plain, bang, "9"],
  "Fixed" => ["#{checked}, default: Flag.new", "new.paid?", "43"],
  "Given" => [checked, "new(status: Flag.new).paid?", "43"]
}
files = {
  "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
  "app/models/flag.rb" => "class Flag\n  def ==(other) = 43\nend\n",
  "app/models/stand.rb" => "module Stand\n  def self.method_missing(*, **) = 31\nend\n",
  "app/models/low_pass.rb" => "class LowPass < TopPass\n  def update!(attrs) = 9\nend\n"
}
models.each do |name, (body, call, _)|
  made = name == "Top" ? "LowPass" : "#{name}Pass"
  files["app/models/#{name.downcase}_pass.rb"] = "class #{name}Pass < ApplicationRecord\n  self.table_name = \"orders\"\n  #{body}\n  def sample = #{made}.#{call}\nend\n"
end
SHOP = { "write" => files }.freeze
CASES = models.map { |name, (_, _, value)| [name, nil, value, "#{name}Pass#sample"] }.freeze
