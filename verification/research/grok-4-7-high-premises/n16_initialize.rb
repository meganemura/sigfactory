# frozen_string_literal: true

# Stand-in of Oauth::Error at Writebook 45422f2.

class Oauth
  class Error < StandardError
    attr_reader :code, :description

    def initialize(code, description = nil)
      @arrived_code = code
      @code = code.to_sym
      @description = description
      super(description || code.to_s)
    end

    attr_reader :arrived_code

    def self.invalid_grant(description = nil)
      new :invalid_grant, description || "gone"
    end
  end
end

e = Oauth::Error.invalid_grant("gone")
puts "factory code=#{e.arrived_code.inspect} class=#{e.arrived_code.class}"

begin
  raise Oauth::Error, "boom"
rescue Oauth::Error => err
  puts "raise initialize arrived code=#{err.arrived_code.inspect} class=#{err.arrived_code.class}"
end
