# frozen_string_literal: true

# Hands a mailer of its own one argument of each class the contract
# types, through deliver_later on Active Job's test adapter and the
# delivery job, on a table of its own in memory, and records the class
# the action got for each. No message leaves it.
require_relative "../../../conformance"

module DeliveredArgumentsConformance; end

Contracts::Conformance.run("delivered_arguments", database: :memory, plan: :required) do |check|
  require "action_mailer"
  require "active_job"
  require "global_id"
  check.table(:sigfactory_delivered_parcels) { |t| t.string :label }
  parcel = DeliveredArgumentsConformance.const_set(:Parcel, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_delivered_parcels"
    include GlobalID::Identification
  end)
  GlobalID.app ||= "sigfactory-conformance"
  got = []
  mailer = DeliveredArgumentsConformance.const_set(:ParcelMailer, Class.new(ActionMailer::Base) do
    define_method(:notice) do |value|
      got << value
      mail(to: "shop@example.com", from: "shop@example.com", subject: "parcel") { |format| format.text { render plain: "" } }
    end
  end)
  ActionMailer::Base.delivery_method = :test
  ActiveJob::Base.queue_adapter = :test
  ActiveJob::Base.logger = Logger.new(nil)
  record = parcel.create!(label: "boxed")
  values = { "NilClass" => nil, "TrueClass" => true, "FalseClass" => false, "Integer" => 3, "Float" => 1.5, "Symbol" => :boxed,
             "String" => "boxed", "ActiveSupport::SafeBuffer" => ActiveSupport::SafeBuffer.new("boxed"), "record" => record }
  check.holds("the mailer's delivery job is Action Mailer's own") { mailer.delivery_job == ActionMailer::MailDeliveryJob }
  check.holds("the app registers no Global ID locator") { GlobalID::Locator.instance_variable_get(:@locators).empty? }
  classes = values.to_h do |name, value|
    got.clear
    adapter = ActiveJob::Base.queue_adapter
    adapter.enqueued_jobs.clear
    mailer.notice(value).deliver_later
    payload = adapter.enqueued_jobs.fetch(0)
    check.holds("the job for #{name} is the delivery job") { payload.fetch(:job) == ActionMailer::MailDeliveryJob }
    # A queue keeps the job as JSON, so it is run from what JSON gives back.
    ActiveJob::Base.execute(JSON.parse(JSON.generate(payload.reject { |key, _| key.is_a?(Symbol) })))
    check.holds("the action ran once for #{name}") { got.size == 1 }
    back = got.fetch(0)
    seen = name == "record" ? (back.instance_of?(parcel) && back.id == record.id ? "record" : back.class.name) : back.class.name
    [name, seen]
  end
  check.saw(classes: classes)
end
