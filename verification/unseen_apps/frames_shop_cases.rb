# frozen_string_literal: true

# What frames.rb finds that FrameWrites alone does not count, in a booted shop where each computed
# send is on an object the checker knows. A type here would mean that nothing else holds the def.
# The writer itself is left out: a send on a value with no type holds every method already.
MORE = {
  "right" => "",
  "sent" => "  send(:alias_method, :late, WORD)\n",
  "proc" => "  def late = WORD.to_sym.to_proc.call(Kernel)\n",
  "local" => "  maker = Kernel.instance_method(WORD)\n  define_method(:late, maker)\n",
  "bound" => "  Module.instance_method(:alias_method).bind_call(self, :late, WORD)\n"
}.freeze
only = ENV.fetch("ONLY", "right")
PAD = <<~RUBY
  class Pad
    WORD = "bindings".chomp("s")
  #{MORE.fetch(only)}
    def held = "a"
    def held=(given)
      given.to_s
    end
    def self.give(how) = Pad.new.public_send(how)
    def self.give_one(how) = Pad.new.public_send("\#{how}=", 1)
    def get
      x = 1
      nil
      x
    end
  end
RUBY
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => { "app/models/pad.rb" => PAD } }.freeze
CASES = [[only, nil, only == "right" ? "1" : "\"s\"", "Pad#get"]].freeze
