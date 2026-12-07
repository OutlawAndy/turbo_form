require 'test_helper'

class DynamicOptionTest < ActionView::TestCase
  setup { @widget = Widget.new }

  test 'dynamic: true points the form at the page it is on' do
    assert_equal '/widgets/new', form_attributes(form_for(@widget, dynamic: true) { '' })['data-turbo-form-url']
  end

  test 'dynamic: names the resource whose page the form is on when it is not its model’s own' do
    assert_equal '/orders/new', form_attributes(form_for(@widget, dynamic: :order) { '' })['data-turbo-form-url']
  end

  test 'a saved record’s form is on that resource’s edit page' do
    @widget.define_singleton_method(:persisted?) { true }
    @widget.define_singleton_method(:to_param) { '7' }

    with_routing do |routes|
      routes.draw { resources(:widgets, only: :update) { resource :summary, only: :edit } }

      assert_equal '/widgets/7/summary/edit', form_attributes(form_for(@widget, dynamic: [ @widget, :summary ]) { '' })['data-turbo-form-url']
    end
  end

  test 'form_with is wired the same way, since form_for funnels through it' do
    assert_equal '/widgets/new', form_attributes(form_with(model: @widget, dynamic: true) { '' })['data-turbo-form-url']
  end

  test "keeps dynamic: out of the form's HTML" do
    assert_nil form_attributes(form_with(model: @widget, dynamic: true) { '' })['dynamic']
  end

  test "keeps the caller's own data attributes" do
    form = form_for(@widget, dynamic: true, html: { data: { controller: 'autosave', turbo: false } }) { '' }
    attributes = form_attributes(form)

    assert_equal 'autosave', attributes['data-controller']
    assert_equal 'false', attributes['data-turbo']
  end

  test 'leaves ordinary forms exactly as Rails renders them' do
    assert_equal form_for(@widget) { '' }, form_for(@widget, dynamic: false) { '' }
  end

  private
  def form_attributes(html)
    Nokogiri::HTML5.fragment(html).at('form').attributes.transform_values(&:value)
  end
end
