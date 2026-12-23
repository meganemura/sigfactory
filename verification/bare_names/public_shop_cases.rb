# frozen_string_literal: true

# A public method that a library runs with a value, by a name that the app
# never writes as a call. Beside it stands one call the checker sees, with 1.
# Each value is what the library hands over.

one = ->(name, given = "item") { "  attr_reader :kept\n  def #{name}(#{given}) = @kept = item\n" }
RUNS = {
  "a predicate that be_ asks" => ["Crate", "", "heavy?", "Crate.new.heavy?(1)"],
  "a predicate that have_ asks" => ["Chest", "", "has_lid?", "Chest.new.has_lid?(1)"],
  "an action of a channel" => ["TalkChannel", " < ActionCable::Channel::Base", "zork_out", "TalkChannel.allocate.zork_out(1)"],
  "an event of a log subscriber" => ["TalkSubscriber", " < ActiveSupport::LogSubscriber", "zork_in", "TalkSubscriber.new.zork_in(1)"],
  "an event of a subscriber" => ["PlainSubscriber", " < ActiveSupport::Subscriber", "zork_by", "PlainSubscriber.new.zork_by(1)"],
  "a mailbox of a job, by perform" => ["ZorkJob", " < ActiveJob::Base", "perform", "ZorkJob.new.perform(1)"],
  "a check by a validator" => ["ZorkValidator", " < ActiveModel::Validator", "validate", "ZorkValidator.allocate.validate(1)"],
  "a cast of a type" => ["ZorkType", " < ActiveModel::Type::Value", "cast_value", "ZorkType.new.cast_value(1)"],
  "an action of a mailer" => ["ZorkMailer", " < ActionMailer::Base", "zork_mail", "ZorkMailer.new.zork_mail(1)"],
  "a comparison" => ["Zork", "", "<=>", "Zork.new.<=>(1)"]
}.freeze
SHOP = { "write" => {
  **RUNS.values.to_h { |name, above, method, _| ["app/models/#{name.gsub(/(?<=.)([A-Z])/, "_\\1").downcase}.rb", "class #{name}#{above}\n#{one[method]}end\n"] },
  "app/models/desk.rb" => "class Desk\n#{RUNS.values.map.with_index { |run, at| "  def go#{at} = #{run.last}\n" }.join}end\n",
  "spec/models/crate_spec.rb" => "require \"rails_helper\"\nRSpec.describe Crate do\n  it { expect(Crate.new).to be_heavy(\"x\") }\n  it { expect(Chest.new).to have_lid(\"x\") }\nend\n"
} }.freeze
CASES = RUNS.map { |form, (name, _, method, _)| [form, nil, "\"x\"", "#{name}##{method}(item)"] }.freeze
