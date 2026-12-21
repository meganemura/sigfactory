# frozen_string_literal: true

# Capture after loading a trusted Action Pack and before app initializers.
# Compare in the same process. No portable identity or future guarantee.
class ResponseBoot
  FORMATS = {html: "text/html", json: "application/json", rss: "application/rss+xml"}.freeze

  def initialize
    @collector = ActionController::MimeResponds::Collector
    @base = ActionController::Base
    @respond = @base.instance_method(:respond_to)
    raise "unexpected responder" unless @respond.owner == ActionController::MimeResponds
    @checks = []
    pin(@collector.singleton_class, :new, Class)
    pin(@collector, :initialize, @collector, :private_method_defined?)
    %i[custom response format format= negotiate_format any_response?].each { |n| pin(@collector, n, @collector) }
    FORMATS.each_key { |key| pin(@collector, key, AbstractController::Collector) }
    pin(Mime.singleton_class, :[], Mime.singleton_class)
    pin(Proc, :call, Proc)
    @types = FORMATS.to_h do |name, text|
      value = Mime[name]
      raise "unexpected MIME" unless value && value.to_s == text && value.to_sym == name
      [name, value]
    end
  end

  def check(controller)
    return :constant unless ActionController::MimeResponds::Collector.equal?(@collector) &&
                            ActionController::Base.equal?(@base)
    return :controller unless controller <= @base && controller.public_method_defined?(:respond_to) &&
                              controller.instance_method(:respond_to) == @respond
    @checks.each do |owner, name, visibility, original|
      return name unless owner.public_send(visibility, name) && owner.instance_method(name) == original
    end
    @types.each do |name, original|
      current = Mime[name]
      return :mime unless current.equal?(original) && current.to_s == FORMATS.fetch(name) && current.to_sym == name
    end
    :unchanged
  rescue StandardError
    :unknown
  end

  # Optional runtime observation on disposable objects. Looking up a
  # singleton class can materialize it. Never substitute a fresh instance
  # for the actual receiver of a call.
  def live(controller, collector)
    result = check(Kernel.instance_method(:singleton_class).bind_call(controller))
    return result unless result == :unchanged
    table = Kernel.instance_method(:singleton_class).bind_call(collector)
    return :unknown unless table <= @collector
    @checks.each do |owner, name, visibility, original|
      next unless owner.equal?(@collector)
      return name unless table.public_send(visibility, name) && table.instance_method(name) == original
    end
    :unchanged
  rescue StandardError
    :unknown
  end

  private

  def pin(table, name, owner, visibility = :public_method_defined?)
    method = table.instance_method(name)
    raise "unexpected #{name}" unless method.owner == owner && table.public_send(visibility, name)
    @checks << [table, name, visibility, method]
  end
end
