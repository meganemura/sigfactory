# Requires graphql 2.6.17 and fiber-storage on the fixture GEM_PATH.
# Run FORM=default, body, clean, binding, rest and send separately with bundle exec ruby -Itest.
require "test_helper"
require "open3"
class GraphqlForward < Minitest::Test
  def test_schema
    form = ENV.fetch("FORM", "default")
    parameters = {
      "default" => 'count:, note: (count = "x")',
      "binding" => 'count:, note: (binding.local_variable_set(:count, "x"))',
      "rest" => 'note: (binding.local_variable_get(:rest)[:count] = "x"), **rest',
      "send" => 'count:, note: (send(:binding).local_variable_set(:count, "x"))',
      "body" => "count:, note: nil",
      "clean" => "count:, note: nil"
    }.fetch(form)
    expected = { "body" => "String/NilClass", "clean" => "Integer/NilClass" }.fetch(form, "String/String")
    Dir.mktmpdir do |root|
      Shop.copy(root,database:true)
      File.open(File.join(root,"Gemfile"),"a") { _1.puts "\ngem 'graphql', '2.6.17'" }
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.graphql_type_arguments = true" }
      Probe.write(root,"app/models/describe_count.rb",<<~SRC)
        class DescribeCount < GraphQL::Schema::Resolver
            type String, null: false
            argument :count, Integer
            argument :note, String, required: false
            def resolve(count:, note: nil)
                [count.class.name, note.class.name].join("/")
            end
        end
      SRC
      Probe.write(root,"app/models/derived_count.rb",<<~SRC)
        class DerivedCount < DescribeCount
          def resolve(#{parameters})
            #{%q{count = "x"} if form == "body"}
            super
          end
        end
      SRC
      Probe.write(root,"app/models/root_query.rb",<<~SRC)
        class RootQuery < GraphQL::Schema::Object
            field :describe_count, resolver: DerivedCount
        end
      SRC
      Probe.write(root,"app/models/store_schema.rb",<<~SRC)
        class StoreSchema < GraphQL::Schema
            allow_legacy_invalid_variable_usages(false)
            query RootQuery
        end
      SRC
      script='require "./config/environment"; puts StoreSchema.execute(%q({describeCount(count:3)})).to_h.fetch("data").fetch("describeCount")'
      Bundler.with_unbundled_env do
        out,err,s=Open3.capture3("bundle","lock","--local",chdir:root)
        assert s.success?,err
        out,err,s=Open3.capture3(RbConfig.ruby,"-e",script,chdir:root)
        assert s.success?,err
        assert_equal expected, out.lines.last.strip
      end
      code,out,err=Shop.sigfactory(root,"rbs")
      assert_equal 0,code,out+err
      rbs = File.read(File.join(root,"sig/sigfactory/describe_count.rbs"))
      puts rbs
      type = form == "clean" ? "::Integer" : "untyped"
      assert_includes rbs, "def resolve: (count: #{type},"
    end
  end
end
