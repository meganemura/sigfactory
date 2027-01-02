# frozen_string_literal: true

require "test_helper"

# The templates of a booted copy of the shop, as Reflect answers them: each
# compiled by its handler without a render, with the template's lines, the
# class whose views it is, and the text of its strict locals; a template
# whose handler fails is kept with the reason, and a file no handler reads
# is no template.
class TemplatesTest < Minitest::Test
  # A contract that says Action View's render renders a partial in the
  # view that renders it, standing on no premise, so it stands anywhere.
  RENDERS = Sigfactory::Contracts::Contract.new(name: "actionview/partial_renders", premises: [], typed: [], guards: [], assumed: [],
                                                renders: [Sigfactory::Templates::RENDER])

  VIEWS = {
    "app/views/layouts/mailer.html.erb" => <<~ERB,
      <html>
        <body>
          <h1><%= store_name %></h1>
          <%= yield %>
        </body>
      </html>
    ERB
    "app/views/receipt_mailer/receipt.html.erb" => <<~ERB,
      <p><%= order_mention(@order) %></p>
      <%= render "orders/line", order: @order, note: nil %>
      <% @order.line_items.each do |item| %>
        <%= item.quantity %>
      <% end %>
    ERB
    "app/views/orders/_line.html.erb" => <<~ERB,
      <%# locals: (order:, note: nil) %>
      <span><%= order.number %></span>
      <%= note&.upcase %>
    ERB
    "app/views/receipt_mailer/receipt.text.broken" => "anything\n",
    "app/views/receipt_mailer/logo.svg" => "<svg/>\n",
    "config/initializers/broken_handler.rb" => <<~RUBY
      ActiveSupport.on_load(:action_view) do
        ActionView::Template.register_template_handler(:broken, ->(_template, _source) { raise ArgumentError, "this handler compiles nothing" })
      end
    RUBY
  }.freeze

  def setup = Shop.require!(self)

  def test_each_template_is_compiled_without_a_render
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      VIEWS.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      status, out, err = Shop.sigfactory(dir, "facts", "--json")
      assert_equal [0, ""], [status, err]
      facts = JSON.parse(out)
      templates = facts.fetch("templates").to_h { [_1.fetch("path"), _1] }

      assert_equal %w[app/views/layouts/mailer.html.erb app/views/orders/_line.html.erb app/views/receipt_mailer/receipt.html.erb app/views/receipt_mailer/receipt.text.broken],
                   templates.keys
      assert_includes facts.dig("inputs", "patterns"), "app/views/**/*"

      receipt = templates.fetch("app/views/receipt_mailer/receipt.html.erb")
      assert_equal({ "handler" => "erb", "format" => "html", "owner" => "::ReceiptMailer", "locals" => nil, "unread" => nil },
                   receipt.slice("handler", "format", "owner", "locals", "unread"))
      # The Ruby keeps the template's lines.
      lines = receipt.fetch("code").lines
      assert_includes lines[0], "order_mention(@order)"
      assert_includes lines[2], "@order.line_items.each"
      assert_includes lines[3], "item.quantity"

      line = templates.fetch("app/views/orders/_line.html.erb")
      assert_equal ["order:, note: nil", nil], line.values_at("locals", "owner")
      assert_includes line.fetch("code").lines[1], "order.number"

      assert_nil templates.fetch("app/views/layouts/mailer.html.erb").fetch("owner")

      broken = templates.fetch("app/views/receipt_mailer/receipt.text.broken")
      assert_equal [nil, "its handler (broken) raised ArgumentError: this handler compiles nothing"], broken.values_at("code", "unread")
    end
  end

  CHECKED = {
    "app/views/receipt_mailer/receipt.html.erb" => <<~ERB,
      <p><%= store_nmae %></p>
      <% @order.line_items.where(quantity: 1).each do |item| %>
        <%= item.quantity %>
      <% end %>
      <%= render "orders/line", order: @order %>
    ERB
    "app/views/orders/_line.html.erb" => <<~ERB
      <%# locals: (order:, note: nil) %>
      <span><%= order.line_items.where(quantity: 2).size %></span>
    ERB
  }.freeze

  # The checker reads each template as the body of a method of its view,
  # and gives back what it found there at the template's own path and line.
  def test_the_checker_reads_a_template_in_its_view
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      CHECKED.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal [0, ""], [status, err]
      views = File.read(File.join(dir, "sig/sigfactory/_views.rbs"))
      assert_includes views, "class ::Sigfactory::Views::ReceiptMailer < ::ActionView::Base\n"
      assert_includes views, "class ::Sigfactory::AnyView < ::ActionView::Base\n"

      facts = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json"))
      project = Sigfactory::Project.open(dir)
      project.reading(facts.libraries&.loaded || [])
      project.templating(Sigfactory::Templates.read(facts, [RENDERS]))

      found = project.diagnostics.map(&:first)
      assert_empty found.select { _1.path == "sig/sigfactory/_views.rbs" }
      misspelled = found.select { _1.path == "app/views/receipt_mailer/receipt.html.erb" && _1.message.include?("store_nmae") }
      assert_equal [[1, 0]], misspelled.map { [_1.line, _1.column] }

      queries = project.queries.select { _1.path.start_with?("app/views/") }
      assert_equal [["app/views/orders/_line.html.erb", 2, "where", "order"], ["app/views/receipt_mailer/receipt.html.erb", 2, "where", "@order"]],
                   queries.map { [_1.path, _1.line, _1.method, _1.origin&.name] }
      assert_empty project.answering_results.results.select { _1.path.start_with?("app/views/") }
    end
  end

  # A literal starts with no name, so the call around it says whether the
  # template or its handler wrote it.
  def test_whose_a_literal_is
    source = "é <%= tag_for(1, \"b\") %>\n<%= [2, 3 + 4] %>\n<%= 5 %>\n"
    text = "@output_buffer.safe_append='é '; @output_buffer.append=( tag_for(1, \"b\") );\n@output_buffer.append=( pick([2, 3 + 4]) );\n@output_buffer.append=( 5 );\n@output_buffer.safe_append=tag_for(6);\n"
    read = Sigfactory::Templates::Read.new(path: "a.html.erb", checked: "a.html.erb.rb", text: text, lines: 3, view: nil, start: 0, named: {})
    whose = ->(line, code, argument: true) { Sigfactory::Templates.written(read, source, line, text.lines[line - 1].index(code), argument:) }
    assert_equal %i[line line], [whose.(1, "1,"), whose.(1, "\"b\"")]
    assert_equal :handler, whose.(1, "'é")
    # The handler's `pick` is no word of the template's.
    assert_equal %i[handler handler handler], [whose.(2, "[2"), whose.(2, "4"), whose.(3, "5")]
    assert_equal :file, whose.(4, "6")
    assert_equal :handler, whose.(1, "\"b\"", argument: false)
    # An operator is no literal, whoever wrote it.
    assert_equal :handler, whose.(2, "+")
  end

  # What a call of the template hands to a method that takes less raises.
  def test_a_literal_that_a_method_does_not_take
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      { "app/helpers/receipts_helper.rb" => "#{File.read(File.join(dir, "app/helpers/receipts_helper.rb"))}\nmodule ReceiptsHelper\n  def stamped(size) = size\nend\n",
        "app/views/receipt_mailer/receipt.html.erb" => "<%= stamped(1) %>\n<%= stamped(1, 2) %>\n<%= \"text\" %>\n" }.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      _, out, = Shop.sigfactory(dir, "check")
      assert_equal ["app/views/receipt_mailer/receipt.html.erb:2:0: [error] Unexpected positional argument\n"], out.lines.grep(%r{\Aapp/views/})
    end
  end

  LOOSE = {
    "app/views/receipt_mailer/receipt.html.erb" => <<~ERB,
      <%= yield %>
      <%= render "receipt_mailer/total", order: @order %>
    ERB
    "app/views/receipt_mailer/_total.html.erb" => <<~ERB
      <p><%= order.number %> <%= store_name %> <%= store_nmae %></p>
      <%= yield %>
    ERB
  }.freeze

  # A partial with no strict locals takes whatever a render passes, so a
  # bare name its view does not answer is a local, untyped, and a name its
  # view answers stays a call.
  def test_a_partial_with_no_strict_locals_reads_a_bare_name_as_a_local
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      LOOSE.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal [0, ""], [status, err]
      facts = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json"))
      templates = facts.templates.to_h { [_1.path, _1] }
      assert_equal %w[app/views/receipt_mailer/receipt.html.erb], templates.fetch("app/views/receipt_mailer/_total.html.erb").rendered_by
      assert_equal %w[order store_nmae], templates.fetch("app/views/receipt_mailer/_total.html.erb").undeclared_locals
      assert_nil templates.fetch("app/views/receipt_mailer/receipt.html.erb").undeclared_locals

      project = Sigfactory::Project.open(dir)
      project.reading(facts.libraries&.loaded || [])
      project.templating(Sigfactory::Templates.read(facts, [RENDERS]))
      assert_empty project.diagnostics.map(&:first).select { _1.path.start_with?("app/views/") }
    end
  end

  SHARED = {
    "app/controllers/orders_controller.rb" => <<~RUBY,
      class OrdersController < ActionController::Base
        def show = nil
      end
    RUBY
    "app/views/orders/show.html.erb" => "<%= order_path(1) %>\n",
    "app/views/receipt_mailer/receipt.html.erb" => "<%= order_url(1) %>\n",
    "app/views/layouts/mailer.html.erb" => <<~ERB
      <a href="<%= order_url(1) %>">Shop</a>
      <%= yield if block_given? %>
    ERB
  }.freeze

  # A template no one controller or mailer owns answers the route helpers
  # every owner has: a controller's views have the path helpers, and a
  # mailer's only the url ones, so a layout of both has the url ones.
  def test_a_template_of_no_one_owner_has_the_route_helpers_every_owner_has
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      SHARED.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal [0, ""], [status, err]
      views = File.read(File.join(dir, "sig/sigfactory/_views.rbs"))
      any = views[/^class ::Sigfactory::AnyView .*?^end\n/m]
      assert_includes any, "  include ::Sigfactory::RouteUrlHelpers\n"
      refute_includes any, "Sigfactory::RoutePathHelpers"

      facts = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json"))
      project = Sigfactory::Project.open(dir)
      project.reading(facts.libraries&.loaded || [])
      project.templating(Sigfactory::Templates.read(facts, [RENDERS]))
      assert_empty project.diagnostics.map(&:first).select { _1.path.start_with?("app/views/") }
    end
  end

  # A class of a gem that only a template names gets a skeleton where the
  # app turns templates on, as one a Ruby file names does. One that answers
  # any call through method_missing, as a Builder does, is an untyped
  # constant: a skeleton would refuse the calls that work.
  # The checker narrows a local after a test and no instance variable.
  def test_a_variable_that_can_be_nil_is_read_through_a_local
    code = "x = 1; if @order; \"é\"; @order.number; end;\n@orders.size; {order: @order}\n"
    read = Sigfactory::Templates::Read.new(path: "a.erb", checked: "a.erb.rb", text: "class V; def template(); #{code}\nend; end\n", lines: 2, view: "V", start: 25, named: {})
    told = Sigfactory::Templates.with_locals(read, %w[@order @other])

    assert_equal "class V; def template(); order_ = @order; other_ = @other; x = 1; if order_; \"é\"; order_.number; end;\n@orders.size; {order: order_}\n\nend; end\n", told.text
    assert_equal({ "order_" => "@order", "other_" => "@other" }, told.named)
    assert_same read, Sigfactory::Templates.with_locals(read, [])
    held = Sigfactory::Templates.with_locals(read, %w[@order @other], %w[@order])
    assert_includes held.text, "order_ = @order || ::Kernel.raise; "
    assert_equal told.named, held.named
    # Another page of the view gets a new order, and this one a loaded one.
    loaded = Sigfactory::Templates.with_locals(read, [], [], { "@order" => "::Order" })
    assert_includes loaded.text, "template(); order_ = @order; x = 1; if order_; "
    assert loaded.text.end_with?("\n# @type ivar @order: ::Order\nend; end\n")
    assert_equal [1, 0], Sigfactory::Templates.place(loaded, 1)
    assert_equal [2, 0], Sigfactory::Templates.place(loaded, 2)
    assert_equal [2, 0], Sigfactory::Templates.place(loaded, 3)
    assert_equal :line, Sigfactory::Templates.written(loaded, code, 2, 0)
    writing = read.with(text: read.text.sub("x = 1", "@order = 1"))
    assert_same writing, Sigfactory::Templates.with_locals(writing, [], [], { "@order" => "::Order" })
  end

  def test_no_local_stands_in_where_the_template_could_tell
    local = ->(code) { Sigfactory::Templates.local_of(code, "@order") }

    assert_equal "order_", local.("@o << '<p class=\"def\">'; @order.number\n")
    assert_nil local.("defined?(@order) && @order.number\n")
    assert_nil local.("order_ = 1; @order.number\n")
    assert_nil local.("def shown = @order\n")
    assert_nil local.("binding.local_variables; @order\n")
    assert_nil Sigfactory::Templates.local_of("@Order", "@Order")
  end

  def test_a_guard_in_a_template_keeps_nil_away_and_the_check_names_the_variable
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      { "app/controllers/orders_controller.rb" => <<~RUBY, "app/views/orders/show.html.erb" => <<~ERB }.each do |path, text|
        class OrdersController < ActionController::Base
          def show
            return if params[:none]

            @shown = Order.find(params[:id])
          end
        end
      RUBY
        <% if @shown %>
          <%= @shown.id %>
          <%= @shown.nmae %>
        <% end %>
        <%= @shown.id %>
      ERB
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_templates = true\nSigfactory.infer_types = true\n", mode: "a")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      found = out.lines.grep(%r{\Aapp/views/orders/show})

      assert_equal %w[3 5], found.map { _1.split(":")[1] }, out + err
      refute_match(/\bshown_/, out)
    end
  end

  def test_a_constant_only_a_template_names_is_asked_about
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      path = File.join(dir, "app/views/receipt_mailer/receipt.html.erb")
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, "<%= Erubi.h(store_name) %>\n<%= Builder::XmlMarkup.new.receipt %>\n")
      # Action View loads Builder only when it compiles a Builder template.
      # An initializer that names the class, as one does to mix a module into
      # it, changes nothing where the check reads that file.
      File.write(File.join(dir, "config/initializers/builder.rb"), "require \"builder\"\nBuilder::XmlMarkup.prepend(Module.new)\n")
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_templates = true\nSigfactory.check_scripts = true\n", mode: "a")
      _, on, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_empty on.lines.grep(%r{\Aapp/views/}), on
      facts = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json"))
      outside = (facts.outside || []).map { _1.namespace.name }
      assert_includes outside, "Erubi"
      refute_includes outside, "Builder::XmlMarkup"
      assert_equal ["Builder::XmlMarkup"], facts.untyped_constants
      assert_includes File.read(File.join(dir, "sig/sigfactory/builder/xml_markup.rbs")), "::Builder::XmlMarkup: untyped\n"
      _, listed, = Shop.sigfactory(dir, "untyped")
      assert_includes listed, "Builder::XmlMarkup answers any call through method_missing", listed
    end
  end

  RENDERED = {
    "app/controllers/orders_controller.rb" => <<~RUBY,
      class OrdersController < ActionController::Base
        helper_method :badge
        def show = nil
        def badge(count) = count.to_s
      end
    RUBY
    "app/controllers/carts_controller.rb" => <<~RUBY,
      class CartsController < ActionController::Base
        helper_method :badge
        def show = nil
        def badge(count) = count.to_s
      end
    RUBY
    "app/views/orders/show.html.erb" => "<%= render \"shared/links\" %>\n<%= render partial: \"shared/mailed\" %>\n",
    "app/views/carts/show.html.erb" => "<%= render(partial: \"shared/links\") %>\n",
    "app/views/receipt_mailer/receipt.html.erb" => "<%= render \"shared/mailed\" %>\n",
    "app/views/shared/_links.html.erb" => "<%= badge(1) %>\n",
    "app/views/shared/_mailed.html.erb" => "<%= badge(2) %>\n"
  }.freeze

  def test_shared_partials_look_up_bare_names_in_each_callers_view
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      RENDERED.merge(
        "app/views/shared/_links.html.erb" => '<%= render "label" %>',
        "app/views/shared/_label.html.erb" => "Shared",
        "app/views/orders/_label.html.erb" => '<%= render "shared/links" %>',
        "app/views/carts/_label.html.erb" => "Cart",
        "app/views/shared/_unknown.html.erb" => '<%= render "notice" %>',
        "app/views/orders/_notice.html.erb" => "Notice"
      ).each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal [0, ""], [status, err]
      facts = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json"))
      templates = facts.templates.to_h { [_1.path, _1] }
      order = templates.fetch("app/views/orders/_label.html.erb")
      assert_equal ["::OrdersController"], order.owners
      assert_equal ["app/views/shared/_links.html.erb"], order.rendered_by
      assert_equal [], order.unrendered&.owners
      assert_equal ["::CartsController"], templates.fetch("app/views/carts/_label.html.erb").owners
      assert_nil templates.fetch("app/views/shared/_label.html.erb").rendered_by
      # Nothing known renders shared/_unknown, so the partial it renders
      # keeps the view of its folder's owner.
      assert_equal ["::OrdersController"], templates.fetch("app/views/orders/_notice.html.erb").owners
    end
  end

  # A controller hands its instance variables to its view, so a template
  # that renders a variable renders the name its controller wrote, in
  # that controller's view. A variable with a write that is not a literal
  # gives no partial: the name could reach a view no write says.
  def test_a_partial_named_in_a_controller_variable_runs_in_that_controllers_view
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      RENDERED.merge(
        "app/controllers/orders_controller.rb" => <<~RUBY,
          class OrdersController < ActionController::Base
            helper_method :badge
            def show
              @above = "shared/badged"
              @below = "shared/plain"
            end
            def badge(count) = count.to_s
          end
        RUBY
        "app/controllers/carts_controller.rb" => <<~RUBY,
          class CartsController < ActionController::Base
            helper_method :badge
            def show
              @above = { partial: "note", locals: { count: rand } }
              @below = params[:below]
            end
            def badge(count) = count.to_s
          end
        RUBY
        "app/views/orders/show.html.erb" => %(<%= render partial: @above %>\n<%= render @below %>\n),
        "app/views/carts/show.html.erb" => %(<%= render @above %>\n<%= render @below if @below %>\n),
        "app/views/shared/_badged.html.erb" => "<%= badge(3) %>\n",
        "app/views/carts/_note.html.erb" => "<%= badge(count) %>\n",
        "app/views/shared/_plain.html.erb" => "plain\n"
      ).each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal [0, ""], [status, err]
      facts = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json"))
      templates = facts.templates.to_h { [_1.path, _1] }
      assert_equal [%w[::OrdersController], %w[::OrdersController]], templates.fetch("app/views/shared/_badged.html.erb").then { [_1.owners, _1.rendered_by] }
      assert_equal %w[::CartsController], templates.fetch("app/views/carts/_note.html.erb").owners
      assert_equal [[], nil], templates.fetch("app/views/shared/_plain.html.erb").then { [_1.owners, _1.rendered_by] }

      project = Sigfactory::Project.open(dir)
      project.reading(facts.libraries&.loaded || [])
      project.templating(Sigfactory::Templates.read(facts, [RENDERS]))
      found = project.diagnostics.map(&:first).select { %w[app/views/shared/_badged.html.erb app/views/carts/_note.html.erb].include?(_1.path) }
      assert_empty found, found.map(&:message).inspect
    end
  end

  # A layout no one owns can run a partial in any view, and a helper
  # renders in the views that mix it in. Neither moves a partial that
  # known views render to the view of no one owner, whose skeleton lacks
  # the helpers each of them has: a partial in its owner's folder keeps
  # that owner, and one in a shared folder runs in the views that are
  # known.
  def test_a_caller_whose_view_is_not_known_keeps_the_known_views
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      RENDERED.merge(
        "app/views/orders/show.html.erb" => %(<%= render "shared/badged" %>\n<%= render "orders/flag" %>\n),
        "app/views/carts/show.html.erb" => %(<%= render "shared/badged" %>\n),
        "app/views/layouts/application.html.erb" => %(<%= render "shared/badged" %>\n<%= yield %>\n),
        "app/helpers/flags_helper.rb" => %(module FlagsHelper\n  def flag = render(partial: "orders/flag")\nend\n),
        "app/views/shared/_badged.html.erb" => "<%= badge(3) %>\n",
        "app/views/orders/_flag.html.erb" => "<%= badge(4) %>\n"
      ).each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal [0, ""], [status, err]
      facts = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json"))
      templates = facts.templates.to_h { [_1.path, _1] }
      badged = templates.fetch("app/views/shared/_badged.html.erb")
      assert_equal [%w[::CartsController ::OrdersController], %w[app/views/carts/show.html.erb app/views/orders/show.html.erb]],
                   [badged.owners, badged.rendered_by]
      assert_equal [%w[::OrdersController], nil], [templates.fetch("app/views/orders/_flag.html.erb").owners, templates.fetch("app/views/orders/_flag.html.erb").rendered_by]

      project = Sigfactory::Project.open(dir)
      project.reading(facts.libraries&.loaded || [])
      project.templating(Sigfactory::Templates.read(facts, [RENDERS]))
      found = project.diagnostics.map(&:first).select { %w[app/views/shared/_badged.html.erb app/views/orders/_flag.html.erb].include?(_1.path) }
      assert_empty found, found.map(&:message).inspect
    end
  end

  # A partial that no render sigfactory reads names, in a folder no owner
  # holds, may run in any view or in none, so the checker does not read
  # it. One that a helper renders is still read, in the view of no one
  # owner, since the views that mix the helper in are its callers.
  def test_a_partial_no_render_names_is_unread
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      RENDERED.merge(
        "app/helpers/flags_helper.rb" => %(module FlagsHelper\n  def flag = render(partial: "shared/flag")\nend\n),
        "app/views/shared/_flag.html.erb" => "flag\n",
        "app/views/shared/_left.html.erb" => "<%= badge(3) %>\n"
      ).each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal [0, ""], [status, err]
      facts = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json"))
      templates = facts.templates.to_h { [_1.path, _1] }
      left = templates.fetch("app/views/shared/_left.html.erb")
      assert_equal [nil, "no render sigfactory reads names it and its folder is no controller's or mailer's, so the views it runs in are not known"],
                   [left.code, left.unread]
      assert templates.fetch("app/views/shared/_flag.html.erb").code

      status, out, err = Shop.sigfactory(dir, "untyped")
      assert_equal [0, ""], [status, err]
      assert_includes out, "app/views/shared/_left.html.erb"
    end
  end

  # A partial in a folder no one owns runs in the view of the owners whose
  # templates render it, and answers what all of them answer.
  def test_a_shared_partial_runs_in_the_view_of_the_owners_that_render_it
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      RENDERED.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal [0, ""], [status, err]
      facts = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json"))
      templates = facts.templates.to_h { [_1.path, _1] }
      links = templates.fetch("app/views/shared/_links.html.erb")
      assert_equal [nil, %w[::CartsController ::OrdersController], %w[app/views/carts/show.html.erb app/views/orders/show.html.erb]],
                   [links.owner, links.owners, links.rendered_by]
      assert_equal %w[::OrdersController ::ReceiptMailer], templates.fetch("app/views/shared/_mailed.html.erb").owners
      # Where no render counts, the partial runs in the view of no one
      # owner, and its locals are the names that view does not answer.
      assert_equal [[], nil], [links.unrendered&.owners, links.unrendered&.rendered_by]
      assert_nil templates.fetch("app/views/orders/show.html.erb").unrendered

      project = Sigfactory::Project.open(dir)
      project.reading(facts.libraries&.loaded || [])
      project.templating(Sigfactory::Templates.read(facts, [RENDERS]))
      found = project.diagnostics.map(&:first).select { _1.path.start_with?("app/views/") }
      assert_equal [["app/views/shared/_mailed.html.erb", 1]], found.map { [_1.path, _1.line] }, found.map(&:message).inspect
      assert_includes found.first.message, "badge"

      # Where no contract says what Action View's render renders, the
      # views of a partial that something renders are not known, so the
      # checker does not read it, and untyped says why.
      reads = Sigfactory::Templates.read(facts, [])
      refute_includes reads.map(&:path), "app/views/shared/_links.html.erb"
      assert_includes reads.map(&:path), "app/views/orders/show.html.erb"
      project.templating(reads)
      found = project.diagnostics.map(&:first).select { _1.path.start_with?("app/views/") }
      assert_equal [], found.map { [_1.path, _1.line] }, found.map(&:message).inspect
      _, out, = Shop.sigfactory(dir, "untyped", contracts: [])
      assert_includes out, "template app/views/shared/_links.html.erb: no contract sigfactory ships says what ActionView::Helpers::RenderingHelper#render renders, " \
                           "so the views that render it are not known, so the checker does not read it"
    end
  end

  # `render layout: "shared/frame" do` in a template renders the partial
  # around its block, and beside a `partial:` the partial around that one. A
  # controller's `layout:` and one beside a page have no underscore, and one
  # after a name is a local, so none of them renders a partial.
  def test_a_layout_that_a_template_renders_is_a_partial
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      {
        "app/controllers/orders_controller.rb" => "class OrdersController < ActionController::Base\n  helper_method :badge\n  def show = render(layout: \"shared/outer\")\n  def badge(count) = count.to_s\nend\n",
        "app/views/orders/show.html.erb" => "<%= render layout: \"shared/frame\" do %>in<% end %>\n<%= render partial: \"row\", layout: \"shared/line\" %>\n<%= render layout: @frame do %>in<% end %>\n<%= render \"row\", layout: \"shared/named\" %>\n<%= render template: \"orders/page\", layout: \"shared/paged\" %>\n",
        "app/views/orders/page.html.erb" => "page\n",
        "app/views/shared/paged.html.erb" => "<%= yield %>\n",
        "app/views/orders/_row.html.erb" => "row\n",
        "app/views/shared/outer.html.erb" => "<%= yield %>\n",
        "app/views/shared/_frame.html.erb" => "<%= badge(1) %><%= yield %>\n",
        "app/views/shared/_line.html.erb" => "<%= badge(2) %><%= yield %>\n",
        "app/views/shared/_outer.html.erb" => "<%= badge(3) %>\n",
        "app/views/shared/_named.html.erb" => "<%= badge(4) %>\n",
        "app/views/shared/_paged.html.erb" => "<%= badge(5) %>\n"
      }.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal [0, ""], [status, err]
      templates = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json")).templates.to_h { [_1.path, _1] }
      %w[frame line].each do |name|
        framed = templates.fetch("app/views/shared/_#{name}.html.erb")
        assert_equal [["::OrdersController"], ["app/views/orders/show.html.erb"]], [framed.owners, framed.rendered_by], name
      end
      %w[outer named paged].each { |name| assert_nil templates.fetch("app/views/shared/_#{name}.html.erb").code, name }
    end
  end

  STREAMED = {
    "app/controllers/orders_controller.rb" => <<~RUBY,
      class OrdersController < ActionController::Base
        helper_method :badge
        def show = nil
        def badge(count) = count.to_s
      end
    RUBY
    "app/views/orders/show.html.erb" => <<~ERB,
      <%= turbo_stream.replace :links, partial: "shared/links", locals: { item: 1 } %>
      <%= turbo_stream.append(:notes, "shared/notes", partial: "shared/quoted") %>
    ERB
    "app/views/shared/_links.html.erb" => "<%= badge(1) %> <%= item %>\n<%= yield %>\n",
    "app/views/shared/_quoted.html.erb" => "<%= badge(2) %>\n"
  }.freeze

  # Turbo renders the partial of a stream action in the view that calls
  # turbo_stream, so that partial runs in the caller's view where a
  # contract on turbo-rails stands. Elsewhere the checker does not read
  # it, and untyped says why. An action given content renders the content,
  # not the partial.
  def test_a_partial_a_stream_renders_runs_in_the_view_of_its_caller_where_the_contract_stands
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      STREAMED.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.check_templates = true\n", mode: "a")
      status, _, err = Shop.sigfactory(dir, "rbs", contracts: [])
      assert_equal [0, ""], [status, err]
      facts = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json"))
      templates = facts.templates.to_h { [_1.path, _1] }
      links = templates.fetch("app/views/shared/_links.html.erb")
      # The partial yields, as a method's body can, and its local is read
      # all the same.
      assert_equal [[], %w[::OrdersController], %w[app/views/orders/show.html.erb], %w[item]],
                   [links.owners, links.streamed&.owners, links.streamed&.rendered_by, links.streamed&.undeclared_locals]
      assert_nil templates.fetch("app/views/shared/_quoted.html.erb").streamed

      project = Sigfactory::Project.open(dir)
      project.reading(facts.libraries&.loaded || [])
      partials = lambda do |contracts|
        project.templating(Sigfactory::Templates.read(facts, contracts))
        project.diagnostics.map(&:first).select { _1.path.start_with?("app/views/shared/") }.map { [_1.path, _1.line] }
      end
      # Only the stream renders _links, so where the stream is not known
      # its views are not known and the checker does not read it.
      assert_empty partials.([RENDERS])
      renders = Sigfactory::Contracts::Contract.new(name: "turbo-rails/stream_partials", premises: [], typed: [], guards: [], assumed: [],
                                                    renders: [Sigfactory::Templates::STREAM])
      assert_empty partials.([RENDERS, renders])
      # Where Action View's render is not known, the stream is not read either.
      assert_empty partials.([renders])

      _, out, = Shop.sigfactory(dir, "untyped", contracts: [RENDERS])
      assert_includes out, "template app/views/shared/_links.html.erb: no contract sigfactory ships says what Turbo::StreamsHelper#turbo_stream renders, " \
                           "so the views that render it are not known, so the checker does not read it"
      # An action given content renders no partial, so nothing names _quoted.
      assert_includes out, "app/views/shared/_quoted.html.erb template: no render sigfactory reads names it"
      _, out, = Shop.sigfactory(dir, "untyped", contracts: [RENDERS, renders])
      refute_includes out, "_links.html.erb"
    end
  end

  # The check prints what the checker finds in a template unless
  # config/sigfactory.rb turns templates off, and untyped names a template
  # no handler compiled.
  def test_the_check_reads_templates_unless_the_app_turns_them_off
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      CHECKED.merge(VIEWS.slice("app/views/receipt_mailer/receipt.text.broken", "config/initializers/broken_handler.rb")).each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      _, on, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal ["app/views/receipt_mailer/receipt.html.erb:1:0"], on.lines.grep(%r{\Aapp/views/}).map { _1[/\A[^:]+:\d+:\d+/] }
      assert_includes on, "store_nmae"
      %w[app/views app/views/receipt_mailer/receipt.html.erb].each do |path|
        _, scoped, = Shop.sigfactory(dir, "check", "--no-baseline", path)
        assert_includes scoped, "store_nmae", path
      end

      status, untyped, = Shop.sigfactory(dir, "untyped")
      assert_equal 0, status
      assert_includes untyped.lines, "app/views/receipt_mailer/receipt.text.broken template: its handler (broken) raised ArgumentError: this handler compiles nothing, so the checker does not read it\n"

      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_templates = false\n", mode: "a")
      _, off, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_empty off.lines.grep(%r{\A(app/views|config/routes)})
    end
  end

  RENAMED = {
    "app/views/receipt_mailer/receipt.html.erb" => <<~ERB,
      <p>store name</p>
      <h1><%= store_name %></h1>
      <%= order_mention(@order) %>
    ERB
    "app/views/receipt_mailer/receipt.text.ruby" => "\n[store_name, order_mention(@order)].join(\" \")\n",
    "app/views/receipt_mailer/receipt.text.broken" => "anything\n",
    "config/initializers/broken_handler.rb" => VIEWS.fetch("config/initializers/broken_handler.rb")
  }.freeze

  def test_the_router_calls_each_action_on_its_source_line
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      # A runner can boot after Rails has drawn routes without locations.
      Probe.write(dir, "config/initializers/routes.rb", "ActionDispatch::Routing::Mapper.route_source_locations = false\n")
      Probe.write(dir, "app/controllers/orders_controller.rb", <<~RUBY)
        class OrdersController < ActionController::Base
          def show = nil
          def index = nil
          def print = nil
        end
      RUBY
      Probe.write(dir, "app/views/orders/show.html.erb", "Order")
      Probe.write(dir, "config/routes.rb", <<~RUBY)
        Rails.application.routes.draw do
          resources :orders, only: [:index, :show] do
            get :print, on: :member
          end
          get "/latest", to: "orders#show"
          get "/dispatch/:action", controller: "orders"
          get "/choose", to: ->(_) { raise "must not run" }
          draw :extra
          get "/up", to: "rails/health#show"
          mount Rack::Files.new(Dir.pwd) => "/files"
        end
      RUBY
      Probe.write(dir, "config/routes/extra.rb", <<~RUBY)
        get "/slip", to: "orders#print"
        get "/missing", to: "orders#missing"
      RUBY
      status, _, err = Shop.sigfactory(dir, "templates", "tmp/compiled")
      assert_equal 0, status, err
      folder = File.join(dir, "tmp/compiled")
      listed = JSON.parse(File.read("#{folder}/templates.json"))
      assert_equal ["::OrdersController#show"], listed.fetch("templates").find { _1["path"].include?("/orders/show.") }.fetch("default_render")
      assert_equal %w[config/routes.rb config/routes/extra.rb], listed.fetch("routes").map { _1.fetch("path") }.sort
      # The app's lambda may call any action; Rack::Files, a library's
      # Rack app, reaches none, so its mount on line 10 holds no name.
      assert_equal [[6, ["::OrdersController"]], [7, ["*"]], [9, ["::Rails::HealthController"]]],
                   listed.fetch("unsettled_routes").select { _1["path"] }.map { [_1.fetch("line"), _1.fetch("controllers")] }
      calls = JSON.parse(File.read("#{folder}/calls.json")).fetch("files")
      reached = calls.flat_map do |file|
        file.fetch("calls").flat_map do |call|
          Array(call["method_decls"]).grep(/::OrdersController#/).map { [file["path"], call.dig("start", "line"), _1] }
        end
      end
      assert_equal [
        ["config/routes.rb.rb", 2, "::OrdersController#index"],
        ["config/routes.rb.rb", 2, "::OrdersController#show"],
        ["config/routes.rb.rb", 3, "::OrdersController#print"],
        ["config/routes.rb.rb", 5, "::OrdersController#show"],
        ["config/routes/extra.rb.rb", 1, "::OrdersController#print"]
      ], reached.sort
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_templates = true\n", mode: "a")
      _, on, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_match %r{^config/routes/extra.rb:2:0.*missing}, on
      refute_match %r{^config/routes.rb:9:}, on
    end
  end

  # A rename cannot follow just the arm of a branch that has a type.
  def test_a_template_keeps_an_untyped_receiver_on_either_arm
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      path = "app/views/receipt_mailer/_line.html.erb"
      FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
      File.write(File.join(dir, path), <<~ERB)
        <%# locals: (flag:, other:) %>
        <%= (flag ? other : "item").strip %>
        <%= (flag ? "item" : other).strip %>
        <%= (flag ? "one" : "two").strip %>
        <%= ["a"][flag ? other : (0..0)]&.size %>
        <%= ["a"][flag ? other : (0..0)].size %>
        <%= ["a"][0..0]&.size %>
      ERB
      status, _, err = Shop.sigfactory(dir, "templates", "tmp/compiled")
      assert_equal [0, ""], [status, err]
      files = JSON.parse(File.read(File.join(dir, "tmp/compiled/calls.json"))).fetch("files")
      calls = files.find { _1["path"] == "#{path}.rb" }.fetch("calls")
      strips = calls.select { _1["method_name"] == "strip" }.sort_by { _1.dig("start", "line") }
      assert_equal %w[untyped untyped typed], strips.map { _1.fetch("kind") }
      assert_equal ["::String#strip"], strips.last.fetch("method_decls")
      sizes = calls.select { _1["method_name"] == "size" }.sort_by { _1.dig("start", "line") }
      assert_equal 3, sizes.size
      assert_equal %w[untyped untyped], sizes.take(2).map { _1.fetch("kind") }
      sizes.take(2).each { |call| refute call.key?("method_decls") }
      assert_equal ["::Array#size"], sizes.last.fetch("method_decls")
    end
  end

  # A call that raises on nil calls the other class's method wherever it
  # calls one at all, so a rename tool can follow it and what is read behind
  # it. The plain reading stays beside that, and a check still reports the
  # nil.
  def test_a_call_that_raises_on_nil_says_what_it_reaches_past_nil
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      path = "app/models/front_desk.rb"
      File.write(File.join(dir, path), <<~RUBY)
        class FrontDesk
          def latest = Order.find_by(note: "gift").customer.name.strip
          def label = Order.find_by(note: "gift").to_s
          def maybe = Order.find_by(note: "gift")&.summary
        end
      RUBY
      calls = reached_at(dir, path)
      assert_equal [["::Order#customer"], ["::Customer#name"], ["::String#strip"]], %w[customer name strip].map { calls.fetch([2, _1]) }
      refute calls.key?([3, "to_s"]), "nil has a method of the name"
      listed = JSON.parse(File.read(File.join(dir, "tmp/compiled/templates.json"))).fetch("noted").find { _1["path"] == path }
      assert_equal File.read(File.join(dir, path)), File.read(File.join(dir, "tmp/compiled", listed.fetch("text")))
      _, out, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_match(/^#{path}:2:.*customer/, out)

      # Where the app gives nil the name, nil's own method may run.
      FileUtils.mkdir_p(File.join(dir, "config/initializers"))
      File.write(File.join(dir, "config/initializers/blank_order.rb"), "class NilClass\n  def customer = nil\nend\n")
      assert_empty reached_at(dir, path)
    end
  end

  # The methods that each call of a file reaches past a nil, as the
  # templates command writes them, by its line and its name.
  def reached_at(dir, path)
    status, _, err = Shop.sigfactory(dir, "templates", "tmp/compiled")
    assert_equal [0, ""], [status, err]
    files = JSON.parse(File.read(File.join(dir, "tmp/compiled/calls.json"))).fetch("files")
    (files.find { _1["path"] == "noted/#{path}" } || { "calls" => [] }).fetch("calls").select { _1["past_nil"] }.to_h { |call| [[call.dig("start", "line"), call["method_name"]], call.dig("past_nil", "method_decls")] }
  end

  # The folder a rename tool reads: each template compiled, with its lines
  # kept, the calls the checker found in it, and a template with no Ruby
  # listed with the reason. It is written whole each time, from the app
  # read again, with the templates off in check.
  def test_the_templates_command_writes_the_compiled_templates_and_their_calls
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      RENAMED.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      status, out, err = Shop.sigfactory(dir, "templates", "tmp/compiled")
      assert_equal [0, ""], [status, err]
      assert_equal "wrote 2 compiled templates, 1 unread, and 13 noted files to tmp/compiled\n", out
      folder = File.join(dir, "tmp/compiled")

      listed = JSON.parse(File.read(File.join(folder, "templates.json")))
      assert_equal({ "version" => 1, "templates" => [
                     { "default_render" => ["::ReceiptMailer#receipt"], "path" => "app/views/receipt_mailer/receipt.html.erb", "handler" => "erb", "compiled" => "app/views/receipt_mailer/receipt.html.erb.rb" },
                     { "default_render" => ["::ReceiptMailer#receipt"], "path" => "app/views/receipt_mailer/receipt.text.broken", "handler" => "broken",
                       "reason" => "its handler (broken) raised ArgumentError: this handler compiles nothing" },
                     { "default_render" => ["::ReceiptMailer#receipt"], "path" => "app/views/receipt_mailer/receipt.text.ruby", "handler" => "ruby", "compiled" => "app/views/receipt_mailer/receipt.text.ruby.rb" }
                   ] }, listed.except("apart", "forwards", "noted", "routes", "unsettled_routes"))
      # helper_method makes the view class declare the mailer's method.
      assert_equal ["::ReceiptMailer#store_name"], listed.fetch("forwards").fetch("::Sigfactory::Views::ReceiptMailer#store_name")
      refute File.exist?(File.join(folder, "app/views/receipt_mailer/receipt.text.broken.rb"))

      calls = JSON.parse(File.read(File.join(folder, "calls.json")))
      compiled_files = calls.fetch("files").reject { _1.fetch("path").start_with?("noted/") }
      assert_equal %w[app/views/receipt_mailer/receipt.html.erb.rb app/views/receipt_mailer/receipt.text.ruby.rb config/routes.rb.rb], compiled_files.map { _1.fetch("path") }
      reached = compiled_files.flat_map do |file|
        compiled = File.read(File.join(folder, file.fetch("path"))).lines
        file.fetch("calls").select { %w[store_name order_mention].include?(_1.fetch("method_name")) }.map do |call|
          line = call.dig("start", "line")
          # A call on template line N is on line N of the compiled text.
          assert_includes compiled.fetch(line - 1), call.fetch("method_name")
          [file.fetch("path"), line, call.fetch("method_name"), call.fetch("kind"), call["method_decls"]]
        end
      end
      assert_equal [
        ["app/views/receipt_mailer/receipt.html.erb.rb", 2, "store_name", "typed", ["::Sigfactory::Views::ReceiptMailer#store_name"]],
        ["app/views/receipt_mailer/receipt.html.erb.rb", 3, "order_mention", "no_method", nil],
        ["app/views/receipt_mailer/receipt.text.ruby.rb", 2, "order_mention", "no_method", nil],
        ["app/views/receipt_mailer/receipt.text.ruby.rb", 2, "store_name", "typed", ["::Sigfactory::Views::ReceiptMailer#store_name"]]
      ], reached.sort

      # Again, after a template changed: the folder is the app's now.
      File.write(File.join(dir, "app/views/receipt_mailer/receipt.html.erb"), "<%= store_name %>\n")
      assert_equal 0, Shop.sigfactory(dir, "templates", "tmp/compiled").first
      first = JSON.parse(File.read(File.join(folder, "calls.json"))).fetch("files").first.fetch("calls").find { _1.fetch("method_name") == "store_name" }
      assert_equal 1, first.dig("start", "line")

      File.write(File.join(dir, "tmp/other.txt"), "keep\n")
      status, _, err = Shop.sigfactory(dir, "templates", "tmp")
      assert_equal [2, "sigfactory: tmp holds files that are not compiled templates; name an empty folder or one this command wrote\n"], [status, err]
      assert File.exist?(File.join(dir, "tmp/other.txt"))
    end
  end

  # The checker reads some Ruby files with notes that a tool running it
  # on the plain files never sees. The checked command writes those texts,
  # which keep every line and column, add comments, and write a def with
  # `end` where a note has to stand in it (Implements.with_ends), with their
  # calls, and the compiled templates unless the app turns them off.
  def test_the_checked_command_writes_the_noted_texts_and_their_calls
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_templates = false\n", mode: "a")
      status, out, err = Shop.sigfactory(dir, "checked", "tmp/checked")
      assert_equal [0, ""], [status, err]
      folder = File.join(dir, "tmp/checked")
      written = File.read(File.join(dir, "Steepfile"))
      assert_equal 0, Shop.sigfactory(dir, "checked", "--frozen", "tmp/checked").first
      assert_equal written, File.read(File.join(dir, "Steepfile"))
      assert_includes File.read(File.join(folder, "Steepfile")), 'check "app"'
      listed = JSON.parse(File.read(File.join(folder, "templates.json")))
      assert_empty listed.fetch("templates"), "the shop turns the templates off"
      assert_empty listed.fetch("routes")
      assert_empty listed.fetch("unsettled_routes")
      noted = listed.fetch("noted")
      assert_equal "wrote 0 compiled templates, 0 unread, and #{noted.size} noted files to tmp/checked\n", out
      assert_includes noted.map { _1.fetch("path") }, "app/models/coupon.rb"
      noted.each do |entry|
        original = File.read(File.join(dir, entry.fetch("path")))
        text = File.read(File.join(folder, entry.fetch("text")))
        assert_equal "noted/#{entry.fetch("path")}", entry.fetch("text")
        assert_equal [Digest::SHA256.hexdigest(original), Digest::SHA256.hexdigest(text)], entry.values_at("original", "digest")
        refute_equal original, text
        # The same tree at the same lines and columns, but for those defs:
        # only comments differ.
        original = Sigfactory::Implements.with_ends(Prism.parse(original).value, original)
        assert_equal Prism.parse(original).value.inspect, Prism.parse(text).value.inspect, entry.fetch("path")
        assert_equal original.lines.size, text.lines.size, entry.fetch("path")
        text.lines.zip(original.lines).each { |noted_line, line| assert noted_line.start_with?(line.chomp), entry.fetch("path") }
      end
      files = JSON.parse(File.read(File.join(folder, "calls.json"))).fetch("files")
      assert_equal noted.map { _1.fetch("text") }.sort, files.map { _1.fetch("path") }.sort
      assert_equal ["typed"], files.map { _1.fetch("status") }.uniq

      RENAMED.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      assert_equal 0, Shop.sigfactory(dir, "checked", "tmp/checked").first
      assert_empty JSON.parse(File.read(File.join(folder, "templates.json"))).fetch("templates"), "the templates are off"
      File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.check_templates = true\n", mode: "a")
      assert_equal 0, Shop.sigfactory(dir, "checked", "tmp/checked").first

      refute_empty JSON.parse(File.read(File.join(folder, "templates.json"))).fetch("templates")
    end
  end

  EAGER = {

    "app/views/receipt_mailer/receipt.html.erb" => <<~ERB,
      <p><%= amount(1) %> <%= total_line(2) %> <%= store_name %></p>
      <p><%= number_with_delimiter(1000) %> <%= link_to("Order", order_url(@order)) %></p>
      <p><%= amout(3) %></p>
    ERB
    "config/initializers/eager.rb" => "Rails.application.config.eager_load = true\n"
  }.freeze

  # An app that loads eagerly, as a test environment does on CI, builds
  # the view class of each controller and mailer before Reflect looks,
  # and each includes the helpers. The helpers still run in a view, so a
  # template reads its helpers, Action View, the route helpers, and the
  # helper methods, and only the misspelled call is refused.
  def test_a_template_reads_its_helpers_when_the_app_loads_eagerly
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      EAGER.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_templates = true\n", mode: "a")
      status, out, err = Shop.sigfactory(dir, "facts", "--json")
      assert_equal [0, ""], [status, err]
      self_types = JSON.parse(out).fetch("namespaces").to_h { [_1.fetch("name"), _1.fetch("self_type")] }
      assert_equal ["ActionView::Base", "ActionView::Base"], self_types.values_at("MoneyHelper", "ReceiptsHelper")

      _, on, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal ["app/views/receipt_mailer/receipt.html.erb:3:0"], on.lines.grep(%r{\Aapp/views/}).map { _1[/\A[^:]+:\d+:\d+/] }
      assert_includes on, "amout"
    end
  end
end
