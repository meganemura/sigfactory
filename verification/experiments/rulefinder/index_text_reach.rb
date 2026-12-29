# frozen_string_literal: true

require_relative "reach"

def classify_text(p, s, controller)
  return :outside unless args(p).one? && !p.block && args(s).empty? && !s.block &&
                         !p.safe_navigation? && !s.safe_navigation?
  r = p.receiver
  return :unknown unless controller && r.is_a?(Prism::CallNode) && r.name == :params &&
                         !r.receiver && args(r).empty? && !r.block && args(p).first.is_a?(Prism::SymbolNode)
  :conditional
end

def text_sites(src, controller)
  labels = []
  chains(src) { |pair, p, s| labels << classify_text(p, s, controller) if pair == %i[[] to_s] }
  labels
end

raise unless text_sites('params[:tea].to_s; params[:tea]&.to_s; list[1].to_s; params[:tea].to_s(2)', true) ==
             %i[conditional outside unknown outside]
raise unless text_sites('params[:tea].to_s', false) == [:unknown]
labels = []
files(ARGV.fetch(0)) do |f, s|
  next unless f.start_with?("app/", "lib/")
  labels.concat(text_sites(s, f.start_with?("app/controllers/")))
end
p labels.tally
