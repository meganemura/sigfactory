# frozen_string_literal: true

# Does Rails look at the value of a method it is handed? Each place runs the
# method four times, with another value each time, and prints what differs.
# The last value raises on every call, so a call on it shows too. A place
# whose method never ran says NOT RUN. For
# `bin/rails runner` in a booted copy of the shop, in the test environment.
require "action_controller"
class Canary < BasicObject
  def method_missing(name, *) = ::Kernel.raise("#{name} was asked of the value")
end
GIVEN = { nil: nil, false: false, true: true, canary: Canary.new }.freeze
module Value
  class << self
    attr_writer :now
    attr_accessor :given

    # Notes that the method ran and gave the value.
    def now
      self.given = true
      @now
    end
  end
end
ActiveRecord::Base.logger = nil

def controller(&setup)
  Class.new(ActionController::Base) do
    def self.name = "ProbesController"
    def show = render(plain: "shown")
    def kept = Value.now
    def around
      yield
      Value.now
    end
    def by(_error = nil)
      head(:gone)
      Value.now
    end
    class_eval(&setup)
  end
end

def ask(klass, action = :show)
  status, _, body = klass.action(action).call(Rack::MockRequest.env_for("/probes"))
  text = +""
  body.each { text << _1 }
  [status, text]
end

def model(&setup)
  Class.new(ApplicationRecord) do
    self.table_name = "customers"
    def self.name = "Customer"
    attr_accessor :seen
    def kept
      (self.seen ||= []) << :kept
      Value.now
    end
    def around
      yield
      kept
    end
    class_eval(&setup)
  end
end

def lived(klass)
  row = klass.new(name: "a", email: "b")
  said = [row.valid?, row.save, row.persisted?]
  said << row.update(name: "c") << klass.find(row.id).name << row.touch << row.destroy.equal?(row) << row.destroyed?
  said << klass.count
end

def job(perform_reads: false, &setup)
  klass = Class.new(ActiveJob::Base) do
    def self.name = "ProbeJob"
    def perform = Value.now
    def kept = Value.now
    def around
      yield
      Value.now
    end
    class_eval(&setup) if setup
  end
  Object.send(:remove_const, :ProbeJob) if Object.const_defined?(:ProbeJob)
  Object.const_set(:ProbeJob, klass)
  klass.queue_adapter = :inline
  queued = klass.perform_later
  ran = klass.perform_now
  perform_reads ? [queued.class.name, Canary === ran ? "the canary" : ran] : queued.class.name
end

PLACES = {
  "action" => -> { ask(controller { def show = (render(plain: "a"); Value.now) }) },
  "action with no render" => -> { ask(controller { def show = Value.now }) },
  **%i[before_action after_action around_action prepend_before_action append_after_action].to_h { |macro| ["#{macro} :m", -> { ask(controller { public_send(macro, macro == :around_action ? :around : :kept) }) }] },
  "around_action reads the action's value" => -> { read = nil; ask(controller { define_method(:show) { render(plain: "a"); Value.now }; define_method(:wrap) { |&run| read = run.call }; around_action(:wrap) }); read.nil? ? "nil" : (Canary === read ? "the canary" : read) },
  "rescue_from with: :m" => -> { ask(controller { rescue_from(StandardError, with: :by); def show = raise("a") }) },
  "before_action if: :m" => -> { ask(controller { before_action(:by, if: :kept) }) },
  "before_action unless: :m" => -> { ask(controller { before_action(:by, unless: :kept) }) },
  "layout :m" => -> { ask(controller { layout(:kept); def show = render(html: "a", layout: true) }) },
  "helper_method" => -> { ask(controller { helper_method(:kept); def show = render(inline: "<%= kept %>") }) },
  "default_url_options" => -> { ask(controller { def default_url_options = Value.now; def show = render(plain: url_for(controller: "orders", action: "index")) }) },
  "skip_before_action" => -> { ask(controller { before_action(:kept); skip_before_action(:kept) }) },
  **%i[before_validation after_validation before_save after_save before_create after_create before_update after_update before_destroy after_destroy after_touch after_initialize after_find
       after_commit after_create_commit after_update_commit after_destroy_commit after_save_commit validate].to_h { |macro| ["#{macro} :m", -> { lived(model { public_send(macro, :kept) }) }] },
  **%i[around_save around_create around_update around_destroy].to_h { |macro| ["#{macro} :m", -> { lived(model { public_send(macro, :around) }) }] },
  "after_rollback :m" => -> { model { after_rollback(:kept) }.then { |klass| klass.transaction { klass.create!(name: "a", email: "b"); raise ActiveRecord::Rollback }; klass.count } },
  "validates if: :m" => -> { lived(model { validates(:email, length: { minimum: 9 }, if: :kept) }) },
  "validates with a method's value" => -> { lived(model { validates(:email, inclusion: { in: :kept }) }) },
  "set_callback" => -> { lived(model { set_callback(:save, :before, :kept) }) },
  "a job's perform" => -> { job },
  "perform_now gives perform's value" => -> { job(perform_reads: true) },
  **%i[before_perform after_perform around_perform before_enqueue after_enqueue around_enqueue].to_h { |macro| ["#{macro} :m", -> { job { public_send(macro, macro.start_with?("around") ? :around : :kept) } }] },
  "discard_on's block" => -> { job { discard_on(StandardError) { Value.now }; def perform = raise("a") } },
  "a mailer's action" => -> { Class.new(ActionMailer::Base) { def self.name = "ProbeMailer"; def hello = (mail(to: "a@example.com", from: "b@example.com", subject: "s", body: "x"); Value.now) }.hello.message.subject },
  "a mailer's before_action" => -> { Class.new(ActionMailer::Base) { def self.name = "ProbeMailer"; before_action(:kept); def kept = Value.now; def hello = mail(to: "a@example.com", from: "b@example.com", subject: "s", body: "x") }.hello.message.subject },
  "a mailer's after_deliver" => -> { Class.new(ActionMailer::Base) { def self.name = "ProbeMailer"; after_deliver(:kept); def kept = Value.now; def hello = mail(to: "a@example.com", from: "b@example.com", subject: "s", body: "x") }.tap { _1.delivery_method = :test }.hello.deliver_now.class.name },
  "define_callbacks" => -> { Class.new { include ActiveSupport::Callbacks; define_callbacks(:run); set_callback(:run, :before, :kept); def kept = Value.now; def run = run_callbacks(:run) { :ran } }.new.run },
  "define_callbacks with a terminator" => -> { Class.new { include ActiveSupport::Callbacks; define_callbacks(:run, terminator: ->(_, given) { given.call == false }); set_callback(:run, :before, :kept); def kept = Value.now; def run = run_callbacks(:run) { :ran } }.new.run },
  "a setter" => -> { (Class.new { def a=(_)
    Value.now
  end }.new.a = 5) },
  "initialize" => -> { Class.new { def initialize = Value.now }.new.class.class },
  "each's block" => -> { [1, 2].each { Value.now } },
  "inherited" => -> { Class.new { def self.inherited(_) = Value.now }.then { Class.new(_1).class } },
  "included" => -> { Module.new { def self.included(_) = Value.now }.then { |mod| Class.new { include mod }.class } },
}.freeze

counts = Hash.new(0)
PLACES.each do |name, run|
  ran = true
  said = GIVEN.to_h do |key, value|
    Value.now = value
    Value.given = false
    Customer.delete_all
    answer = begin
      run.call
    rescue StandardError, NotImplementedError => e
      "#{e.class}: #{e.message.lines.first.to_s.strip[0, 90]}"
    end
    ran &&= Value.given
    [key, answer.inspect]
  end
  same = said.values.uniq.size == 1
  next puts("NOT RUN #{name}") unless ran || !same
  counts[same ? "dropped" : "READ"] += 1
  puts "#{same ? "dropped" : "READ   "} #{name.ljust(42)} #{same ? said.values.first[0, 90] : said.map { |k, v| "#{k}: #{v[0, 60]}" }.join(" | ")}"
end
puts counts.map { |word, count| "#{word} #{count}" }.join(", ")
