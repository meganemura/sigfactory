# A private method of a helper whose send settles by the calls the Ruby files
# show, and a partial that calls it with another name. Where nothing says
# which view renders the partial, its handler's Ruby is not read.
APPLICATION = File.read(File.expand_path(File.join(ENV.fetch("SHOP_ROOT", "test/fixture/shop"), "config/application.rb")))
NOTE = lambda do |name, key|
  <<~TEXT
    class Sent#{name}Note
      def self.has_note_#{key}(name)
        class_eval "def \#{name} = 1"
      end

      has_note_#{key} :body

      def title = "t"

      def label = title
    end
  TEXT
end
HELPER = lambda do |name, key|
  <<~TEXT
    module Sent#{name}Helper
      def head_#{key} = pass_#{key}(:const_get, :title)

      private

      def pass_#{key}(name, value) = Sent#{name}Note.public_send(name, value)
    end
  TEXT
end
ALL = { "control" => "Control", "partial" => "Partial" }.freeze
KEYS = ENV["ONLY"] ? ALL.slice(*ENV["ONLY"].split(",")) : ALL
SHOP = {
  "write" => {
    "config/application.rb" => APPLICATION.sub(/^    config\.to_prepare do\n.*?^    end\n/m, "")
  }.merge(KEYS.flat_map { |key, name| [["app/models/sent_#{key}_note.rb", NOTE.(name, key)], ["app/helpers/sent_#{key}_helper.rb", HELPER.(name, key)]] }.to_h,
          KEYS.key?("partial") ? { "app/views/loose/_partial.html.erb" => "<%= pass_partial(kind, :title) %>\n" } : {}),
  "config" => ["Sigfactory.check_templates = true"]
}.freeze
CASES = KEYS.map { |key, name| [key, nil, key == "partial" ? "1" : "\"t\"", "Sent#{name}Note#label"] }.freeze
if ENV["RUN"]
  puts SentPartialNote.new.label.inspect
  view = ActionView::Base.with_empty_template_cache.with_view_paths([Rails.root.join("app/views").to_s])
  view.extend(SentPartialHelper).render(partial: %w[loose partial].join("/"), locals: { kind: :"has_#{"note"}_partial" })
  puts SentPartialNote.new.label.inspect
end
