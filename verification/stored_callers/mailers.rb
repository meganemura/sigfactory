# frozen_string_literal: true

# A mailer's action that keeps a parameter for its template, and a job's
# perform, called with nil. The template calls @user.name. "quiet" is a call
# that works, where a finding at the caller would be false.
#
#   bin/rails runner verification/stored_callers/mailers.rb   # by its full path
require "action_view/testing/resolvers"

READS = "Hello <%= @user.name %>"
PLAIN = "Hello"
ActionMailer::Base.delivery_method = :test
ActiveJob::Base.queue_adapter = :test
ActiveJob::Base.logger = ActionMailer::Base.logger = Logger.new(nil)

# A mailer of the name "Notes" with these templates, and what the block adds.
def mailer(parent: ActionMailer::Base, name: "Notes", **templates, &body)
  templates = { "notes/reset.text" => READS } if templates.empty?
  Class.new(parent) do
    define_singleton_method(:name) { name }
    self.mailer_name = name.underscore
    default from: "shop@example.com", to: "a@example.com", subject: "Hi"
    prepend_view_path ActionView::FixtureResolver.new(templates.transform_keys { "#{_1}.erb" })
    define_method(:reset) do |user|
      @user = user
      mail
    end
    class_exec(&body) if body
  end
end

ROWS = {} # rubocop:disable Style/MutableConstant
def row(name, &block) = ROWS[name] = block

row("control: delivered") { mailer.reset(nil).deliver_now }
row("run: never delivered") { mailer.reset(nil) }
row("run: handed to a queue") do
  Object.const_set(:Notes, mailer)
  Notes.reset(nil).deliver_later
end
row("run: a before_action that answers") { mailer { before_action { self.response_body = "" } }.reset(nil).deliver_now }
row("run: a rescue_from in the mailer") { mailer { rescue_from(StandardError) { |_| nil } }.reset(nil).deliver_now }
row("template: the class has a default template_name") { mailer("notes/reset.text" => READS, "notes/plain.text" => PLAIN) { default template_name: "plain" }.reset(nil).deliver_now }
row("template: the class has a default template_path") { mailer("notes/reset.text" => READS, "other/reset.text" => PLAIN) { default template_path: "other" }.reset(nil).deliver_now }
row("template: the class has a default body") { mailer { default body: "Hello" }.reset(nil).deliver_now }
row("template: options from a hash") do
  mailer("notes/reset.text" => READS, "notes/plain.text" => PLAIN) do
    define_method(:options) { { template_name: "plain" } }
    define_method(:reset) { |user| (@user = user) || mail(**options) }
  end.reset(nil).deliver_now
end
row("template: a mail of the app's own") do
  mailer("notes/reset.text" => READS, "notes/plain.text" => PLAIN) { define_method(:mail) { |headers = {}, &block| super(headers.merge(template_name: "plain"), &block) } }.reset(nil).deliver_now
end
row("template: another action calls this one") do
  mailer("notes/reset.text" => READS, "notes/welcome.text" => PLAIN) { define_method(:welcome) { |user| reset(user) } }.welcome(nil).deliver_now
end
row("template: a subclass with a folder of its own") do
  mailer("gifts/reset.text" => PLAIN, parent: mailer, name: "Gifts").reset(nil).deliver_now
end
row("template: a view path that the action adds") do
  mailer do
    define_method(:reset) do |user|
      @user = user
      prepend_view_path ActionView::FixtureResolver.new("notes/reset.text.erb" => PLAIN)
      mail
    end
  end.reset(nil).deliver_now
end
row("template: a mail with a block came first") do
  mailer do
    define_method(:reset) do |user|
      @user = user
      mail { |format| format.text { render plain: "Hello" } }
      mail
    end
  end.reset(nil).deliver_now
end
row("template: a helper writes the view's variable") do
  mailer("notes/reset.text" => "<% choose %>#{READS}") { helper(Module.new { def choose = @user ||= Struct.new(:name).new("a") }) }.reset(nil).deliver_now
end

# A job, whose perform calls the method on nil itself.
def job(&body)
  Class.new(ActiveJob::Base) do
    define_singleton_method(:name) { "GreetJob" }
    define_method(:perform) { |user| user.name }
    class_exec(&body) if body
  end
end
row("job: control, perform_now") { job.perform_now(nil) }
row("job: perform_later") { job.perform_later(nil) }
row("job: perform_now with discard_on") { job { discard_on NoMethodError }.perform_now(nil) }
row("job: a before_perform that stops it") { job { before_perform { throw :abort } }.perform_now(nil) }

pattern = Regexp.new(ENV.fetch("ONLY", ""))
ROWS.each do |name, block|
  next unless name.match?(pattern)

  block.call
  puts "quiet   #{name}"
rescue NoMethodError, ActionView::Template::Error => e
  puts "raises  #{name} (#{e.message.lines.first.strip})"
rescue StandardError => e
  puts "other   #{name} (#{e.class}: #{e.message.lines.first.strip})"
end
