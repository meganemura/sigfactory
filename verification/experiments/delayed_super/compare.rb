# frozen_string_literal: true

class Parent
  def observe(*args, **kw, &blk)
    [args, kw, blk&.call]
  end

  def self.observe(*args, **kw, &blk)
    [args, kw, blk&.call]
  end
end

def packets(tag)
  [[], [tag]].product([{}, { key: tag }], [nil, tag])
end

def callback(tag)
  proc { tag } if tag
end

def expected(form, signature, early, late)
  args, kw, blk = early
  case form
  when "super(...)"
    early
  when "super(:prefix, ...)"
    [[:prefix, *args], kw, blk]
  when "super()"
    [[], {}, blk]
  when "super(*args, **kw)"
    [late[0], late[1], blk]
  when "super(*args, **kw, &blk)"
    late
  when "super(&nil)"
    [[], {}, nil]
  when "super"
    signature == "..." ? early : :implicit_argument_error
  else
    raise form
  end
end

def invoke(receiver, args, kw, blk)
  receiver.observe(*args, **kw, &callback(blk))
rescue RuntimeError => error
  raise unless error.message.include?("implicit argument")

  :implicit_argument_error
end

forms = ["super(...)", "super(:prefix, ...)", "super()", "super(*args, **kw)",
         "super(*args, **kw, &blk)", "super(&nil)", "super"]
wrappers = ["%s", "-> { %s }.call", "[1].map { %s }.first", "begin; %s; end"]
tails = ["...", "*xs, **ks", "*xs, **ks, &saved", "*xs, **ks, &"]
kinds = [:define_method, :define_singleton_method]
counts = Hash.new(0)

tails.product([false, true], kinds, forms, wrappers).each do |tail, leading, kind, form, wrapper|
  next if form.include?("...") && tail != "..."

  signature = leading ? "unused, #{tail}" : tail
  child = Class.new(Parent)
  child.class_eval <<~RUBY
    def self.install(#{signature})
      #{kind}(:observe) do |*args, **kw, &blk|
        #{format(wrapper, form)}
      end
    end
  RUBY
  receiver = kind == :define_method ? child.new : child
  packets(:early).each do |early|
    args, kw, blk = early
    prefix = leading ? [:unused] : []
    packets(:late).each do |late|
      child.install(*prefix, *args, **kw, &callback(blk))
      actual = invoke(receiver, *late)
      prediction = expected(form, signature, early, late)
      unless actual == prediction
        abort [signature, kind, form, wrapper, early, late, prediction, actual].inspect
      end
      category = prediction == :implicit_argument_error ? :raised : :forwarded
      counts[form == "super" ? category : :explicit] += 1
    end
  end
end
p counts

# Keep the installation alive across calls and vary only the splat syntax.
class Repeated < Parent
  def self.install(...)
    define_method(:observe) { |*args, **kw, &blk| super(:prefix, ...) }
  end
end

receiver = Repeated.new
args = []
kw = {}
Repeated.install(*args, **kw, &nil)
single = Array.new(3) { receiver.observe.first.size }
Repeated.install(*[], *args, **kw, &nil)
double = Array.new(3) { receiver.observe.first.size }
p single_splat: single, double_splat: double
