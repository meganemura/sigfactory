# frozen_string_literal: true

require_relative "ivar_prefix"

def parse_method(body)
  Prism.parse("def action; #{body}; end").value.statements.body.first
end

['@u.f', 'a = @u.f.g(reset)', 'return if @u.f', '@title = "ok"; @u.f'].each do |body|
  raise body unless IvarPrefix.extract(parse_method(body), :@u)
end
['reset; @u.f', '@u = "bad"; @u.f', 'f(reset, @u.f)', '@title = "#{reset}"; @u.f'].each do |body|
  raise body if IvarPrefix.extract(parse_method(body), :@u)
end
raise unless IvarPrefix.literal_callback(parse_method("@title = true"), :@u, "Prefix.receiver")
raise if IvarPrefix.literal_callback(parse_method("@u = true"), :@u, "Prefix.receiver")
