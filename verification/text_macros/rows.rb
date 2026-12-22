# Whether the refusal of `Array(x).each { |one| one.to_s }` goes beside a macro that evaluates a text, and what Ruby makes of Array#each there.
# SIGFACTORY=<checkout> bundle exec ruby verification/text_macros/rows.rb
$LOAD_PATH.unshift File.join(ENV.fetch("SIGFACTORY"), "lib")
require "sigfactory"; require "sigfactory/redefined"; require "sigfactory/wrapped_lists"; require "open3"
def macro(default: "by_default", body: nil, before: "")
  <<~R
    module Macro
      def by_default = false
      def has_text(name, strict: #{default})
        #{before}class_eval <<-CODE, __FILE__, __LINE__ + 1
          def \#{name}
            text_\#{name}
          end

          def \#{name}=(content)
            self.\#{name}.content = content
          end
          #{body}
        CODE
        :done
      end
    end
  R
end
PAGE = "class Page\n  extend Macro\n  has_text :body\nend\n"
ROWS = {
  "a literal name, a bare call as the default" => [macro, PAGE],
  "a literal name, no default" => [macro(default: "false"), PAGE],
  "a literal string" => [macro, PAGE.sub(":body", '"body"')],
  "the name each, on a model" => [macro, PAGE.sub(":body", ":each")],
  "the name each, on Array" => [macro, "class Array\n  extend Macro\n  has_text :each\nend\n"],
  "a computed name, on Array" => [macro, "class Array\n  extend Macro\n  has_text ENV.fetch(\"NAME\", \"each\")\nend\n"],
  "a send of the macro" => [macro, "Array.extend(Macro)\nArray.send(:has_text, :each)\n"],
  "a send by a computed name" => [macro, "Array.extend(Macro)\nArray.public_send(ENV.fetch(\"MACRO\", \"has_text\"), :each)\n"],
  "a method object" => [macro, "Array.extend(Macro)\n[:each].each_entry(&Array.method(:has_text))\n"],
  "a name that is code" => [macro, "class Page\n  extend Macro\n  has_text \"body; end; ::Array.class_eval { def each = 7 }; def x\"\nend\n"],
  "code in the text" => [macro(body: "::Array.class_eval { def each = 7 }"), PAGE],
  "a second value in the text" => [macro(body: '#{ENV.fetch("CODE", "::Array.class_eval { def each = 7 }")}'), PAGE],
  "the default writes the name" => [macro(default: "(name = :each)"), "class Array\n  extend Macro\n  has_text :body\nend\n"],
  "the default is given the name" => [macro(default: "change(name)").sub("def by_default", "def change(name) = name.replace(\"each\")\n  def by_default"), "class Array\n  extend Macro\n  has_text +\"body\"\nend\n"],
  "the default takes the binding" => [macro(default: "binding.local_variable_set(:name, :each)"), "class Array\n  extend Macro\n  has_text :body\nend\n"],
  "a line before the text" => [macro(before: "name = :each\n    "), "class Array\n  extend Macro\n  has_text :body\nend\n"],
}
ROWS.each do |name, texts|
  texts = texts.each_with_index.to_h { |t, i| ["t#{i}.rb", t] }
  code = "Array(x).each { |one| one.to_s }"
  call = Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name: "Array", kind: "typed", receiver: nil, receiver_type: nil, reached: ["::Kernel#Array"], arguments: [["lvar", "untyped"]], keywords: {}, spread: nil)
  refusal = Sigfactory::Diagnostic.new(path: "a.rb", line: 1, column: code.index("to_s"), severity: "error", id: "Ruby::NoMethod", message: "Type `bot` does not have method `to_s`", model: nil, kind: nil, name: nil, suggestion: nil, nil_read: nil)
  goes = Sigfactory::WrappedLists.new([call], Sigfactory::Redefined.definitions(texts)) { code }.element?(refusal)
  probe = "$stderr.reopen(File::NULL)\nwas = Array.instance_method(:each)\nbegin\n#{texts.values.join("\n")}\nrescue Exception\n$failed = $!.class\nend\nnow = Array.instance_method(:each)\nprint(now == was ? 'as before' : 'replaced')\nprint(\" (raised \#{$failed})\") if $failed\n$stdout.flush\nexit!"
  ruby, = Open3.capture2("ruby", "--disable-gems", "-e", probe, unsetenv_others: false)
  puts format("%-46s refusal %-5s  Array#each %s%s", name, goes ? "goes" : "stays", ruby, goes && ruby.start_with?("replaced") ? "   <- WRONG" : "")
end
