# frozen_string_literal: true

# Asks DurationSums.given of CHECKOUT whether open_timeout may be a length, with no call of the checker, and lets Ruby run each form.
$LOAD_PATH.unshift("#{ENV.fetch("CHECKOUT")}/lib"); require "sigfactory"; require "sigfactory/duration_sums"; require_relative "forms"
FORMS.each do |name, (body, value, before)|
  text = "class Odd\n  #{body}\n\n  def ask(b = nil)\n    #{before}\n    http = Net::HTTP.new(\"a\")\n    http.open_timeout, rest = #{value}, 2\n    http.open_timeout\n  end\nend\n"
  held = Sigfactory::DurationSums.given([], { "app/models/odd.rb" => text }, library: ->(_) { true }).include?("open_timeout")
  puts "#{name}\t#{held}\t#{text.dump}"
end
