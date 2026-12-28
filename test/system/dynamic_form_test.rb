require 'application_system_test_case'

class DynamicFormSystemTest < ApplicationSystemTestCase
  test 'a trigger reloads the form as the user has it, keeping what else they typed' do
    visit new_widget_path
    fill_in 'Notes', with: 'kept'

    expect_dynamic_form_request { select 'fruit', from: 'Category' }
    select 'banana', from: 'Flavor'

    assert_field 'Notes', with: 'kept'
    assert_current_path new_widget_path, ignore_query: true
  end

  test 'expect_dynamic_form_request waits from inside within' do
    visit new_widget_path

    within('form') { expect_dynamic_form_request { select 'fruit', from: 'Category' } }

    assert_select 'Flavor', with_options: [ 'banana' ]
  end

  test 'Turbo renders the page by morphing it' do
    visit new_widget_path
    execute_script %(addEventListener("turbo:render", ({ detail }) => window.renderMethod = detail.renderMethod))

    expect_dynamic_form_request { select 'fruit', from: 'Category' }

    assert_equal 'morph', evaluate_script('window.renderMethod')
  end

  test "a trigger naming an event that doesn't bubble still fires on it" do
    visit new_widget_path
    execute_script %(document.getElementById("widget_notes").dataset.turboFormTrigger = "blur")

    # Dispatched by hand because Cuprite's own blur bubbles, and a browser's doesn't.
    expect_dynamic_form_request { execute_script %(document.getElementById("widget_notes").dispatchEvent(new FocusEvent("blur"))) }
  end

  test "a trigger added to the page listens for a custom event, like another controller's" do
    visit new_widget_path
    execute_script %(document.getElementById("widget_notes").dataset.turboFormTrigger = "autocomplete:selected")

    expect_dynamic_form_request { execute_script %(document.getElementById("widget_notes").dispatchEvent(new CustomEvent("autocomplete:selected", { bubbles: true }))) }
  end

  test 'a widget built around the trigger keeps its focus while the rest of the page reloads' do
    visit new_widget_path
    choose_category_in_widget 'fruit'

    assert_selector 'h1', text: 'New fruit widget'
    assert_select 'Flavor', options: %w[apple banana cherry]
    assert_equal 'category-widget', evaluate_script('document.activeElement.id')
  end

  test 'a widget built around the trigger keeps its focus while its frame reloads' do
    visit new_widget_path
    set_cookie('framed', '1')
    visit new_widget_path
    choose_category_in_widget 'fruit'

    assert_select 'Flavor', options: %w[apple banana cherry]
    assert_equal 'category-widget', evaluate_script('document.activeElement.id')
  end

  test 'a widget hears that it was morphed, whether its page or its frame reloaded' do
    visit new_widget_path
    [ nil, '1' ].each do |framed|
      set_cookie('framed', framed) if framed
      visit new_widget_path
      execute_script <<~JS
        window.resyncs = 0
        const flavor = document.getElementById("flavor-field")
        flavor.addEventListener("turbo:morph-element", ({ target }) => target == flavor && window.resyncs++)
      JS

      expect_dynamic_form_request { select 'fruit', from: 'Category' }

      assert_equal 1, evaluate_script('window.resyncs')
    end
  end

  test 'a permanent widget is left alone' do
    visit new_widget_path
    execute_script <<~JS
      const widget = document.getElementById("flavor-field")
      widget.dataset.turboPermanent = ""
      widget.append(Object.assign(document.createElement("p"), { id: "drawn-in-the-browser" }))
    JS

    expect_dynamic_form_request { select 'fruit', from: 'Category' }

    assert_selector 'h1', text: 'New fruit widget'
    assert_selector '#drawn-in-the-browser', visible: :all
  end

  test 'a button trigger sends its own name and value, as a submit button would' do
    visit new_widget_path
    expect_dynamic_form_request { select 'fruit', from: 'Category' }

    expect_dynamic_form_request { click_on 'Vegetables' }

    assert_select 'Category', selected: 'vegetable'
    assert_select 'Flavor', options: %w[carrot pea turnip]
  end

  test 'the form knows which field triggered the reload' do
    visit new_widget_path
    execute_script %(document.getElementById("widget_notes").dataset.turboFormTrigger = "")

    expect_dynamic_form_request { select 'fruit', from: 'Category' }
    assert_selector '#flavor-field[data-category-changed=true]'

    execute_script %(document.getElementById("widget_notes").dataset.turboFormTrigger = "")
    expect_dynamic_form_request { fill_in 'Notes', with: 'abc' }
    assert_selector '#flavor-field[data-category-changed=false]'
  end

  test 'a second trigger reloads again' do
    visit new_widget_path

    expect_dynamic_form_request { select 'fruit', from: 'Category' }
    expect_dynamic_form_request { select 'vegetable', from: 'Category' }

    assert_select 'Flavor', options: %w[carrot pea turnip]
  end

  test 'a trigger after a failed save reloads the form it failed on' do
    visit new_widget_path
    click_on 'Save'
    assert_text "Flavor can't be blank"

    expect_dynamic_form_request { select 'fruit', from: 'Category' }

    assert_current_path new_widget_path, ignore_query: true
    assert_select 'Flavor', options: %w[apple banana cherry]
  end

  test 'a trigger inside a frame reloads only the frame' do
    visit new_widget_path
    set_cookie('framed', '1')
    visit new_widget_path

    expect_dynamic_form_request { select 'fruit', from: 'Category' }

    assert_select 'Flavor', options: %w[apple banana cherry]
    assert_selector 'h1', text: 'New widget'
  end

  test 'a trigger inside a frame that targets the page reloads the page' do
    visit new_widget_path
    set_cookie('framed', '1')
    set_cookie('frame_target', '_top')
    visit new_widget_path

    expect_dynamic_form_request { select 'fruit', from: 'Category' }

    assert_selector 'h1', text: 'New fruit widget'
  end

  test "the form and its frame are busy while the trigger's request is out" do
    visit new_widget_path
    set_cookie('framed', '1')
    visit new_widget_path
    execute_script <<~JS
      window.busy = []
      new MutationObserver(records => records.forEach(({ target }) => window.busy.push(`${target.localName}:${target.getAttribute("aria-busy")}`)))
        .observe(document.body, { attributeFilter: [ "aria-busy" ], subtree: true })
    JS

    expect_dynamic_form_request { select 'fruit', from: 'Category' }

    assert_equal %w[form:true turbo-frame:true], evaluate_script('window.busy').first(2)
    assert_no_selector '[aria-busy], turbo-frame[busy]'
  end

  test 'a trigger with an action of its own renders the Turbo Stream it answers with' do
    visit new_widget_path
    expect_dynamic_form_request { select 'fruit', from: 'Category' }
    execute_script %(addEventListener("turbo:render", () => window.pageRendered = true))

    expect_dynamic_form_request { select 'banana', from: 'Flavor' }

    assert_selector '#summary', text: 'A banana widget'
    assert_nil evaluate_script('window.pageRendered')
  end

  test 'a button with an action of its own renders the stream a failed validation answers with' do
    visit new_widget_path

    expect_dynamic_form_request { click_on 'Summarize' }

    assert_selector '#summary', text: "Flavor can't be blank"
  end

  test 'a trigger on the input event sends the form once typing pauses' do
    visit new_widget_path
    execute_script %(document.getElementById("widget_notes").dataset.turboFormTrigger = "")
    execute_script %(window.visits = 0; addEventListener("turbo:visit", () => window.visits++))

    expect_dynamic_form_request { fill_in 'Notes', with: 'abc' }

    assert_equal 1, evaluate_script('window.visits')
    assert_field 'Notes', with: 'abc'
  end

  test 'a trigger with its debounce turned off sends the form on every input' do
    visit new_widget_path
    execute_script %(Object.assign(document.getElementById("widget_notes").dataset, { turboFormTrigger: "", turboFormDebounce: "0" }))

    execute_script %(window.fetches = 0; const { fetch } = window; window.fetch = (...args) => (window.fetches++, fetch(...args)))

    expect_dynamic_form_request { fill_in 'Notes', with: 'abc' }

    assert_equal 3, evaluate_script('window.fetches')
  end

  test 'a debounced trigger gone from the page by the time it would fire sends nothing' do
    visit new_widget_path
    execute_script %(document.getElementById("widget_notes").dataset.turboFormTrigger = "")
    execute_script %(window.fetches = 0; const { fetch } = window; window.fetch = (...args) => (window.fetches++, fetch(...args)))

    fill_in 'Notes', with: 'abc'
    execute_script %(document.getElementById("widget_notes").remove())
    sleep 0.4 # past the debounce

    assert_equal 0, evaluate_script('window.fetches')
  end

  test 'what is typed while a debounced request is out survives its response' do
    visit new_widget_path
    set_cookie('delay_', '0.5')
    execute_script %(Object.assign(document.getElementById("widget_notes").dataset, { turboFormTrigger: "", turboFormDebounce: "100" }))
    notes = find_field('Notes')

    expect_dynamic_form_request do
      notes.send_keys('ab')
      sleep 0.2 # the debounce has fired and its request is out
      notes.send_keys('c')
    end

    assert_equal 'abc', evaluate_script(%(document.getElementById("widget_notes").value))
  end

  test 'a response overtaken by a later one is not rendered over it' do
    visit new_widget_path
    execute_script <<~JS
      const { fetch } = window
      window.fetch = async (url, options) => {
        const response = await fetch(url, options)
        if (options.body.get("widget[category]") == "fruit") await new Promise(resolve => setTimeout(resolve, 500))
        return response
      }
    JS

    # In one script, since Cuprite waits out the network after each select
    execute_script <<~JS
      const category = document.getElementById("widget_category")
      for (const value of [ "fruit", "vegetable" ]) {
        category.value = value
        category.dispatchEvent(new Event("change", { bubbles: true }))
      }
    JS
    sleep 1 # both responses are in

    assert_select 'Flavor', options: %w[carrot pea turnip]
  end

  test 'a submit started while a trigger is out finishes' do
    visit new_widget_path
    set_cookie('delay_fruit', '0.3')
    set_cookie('delay_create', '0.8')

    submit_after_choosing_fruit

    assert_text "Flavor can't be blank"
    assert_select 'Flavor', options: %w[apple banana cherry]
  end

  test 'a response arriving after a failed save leaves its errors alone' do
    visit new_widget_path
    set_cookie('delay_fruit', '0.8')

    submit_after_choosing_fruit

    assert_text "Flavor can't be blank"
    sleep 1 # the trigger's response is in
    assert_text "Flavor can't be blank"
  end

  test 'a debounced trigger due while a submit is out sends nothing' do
    visit new_widget_path
    set_cookie('delay_create', '0.8')
    execute_script %(Object.assign(document.getElementById("widget_notes").dataset, { turboFormTrigger: "", turboFormDebounce: "100" }))
    execute_script <<~JS
      window.triggers = 0
      const { fetch } = window
      window.fetch = (url, options) => (options.method == "PATCH" && window.triggers++, fetch(url, options))

      const notes = document.getElementById("widget_notes")
      notes.dispatchEvent(new Event("input", { bubbles: true }))
      notes.form.requestSubmit()
    JS

    assert_text "Flavor can't be blank"
    assert_equal 0, evaluate_script('window.triggers')
  end

  test 'a trigger works again after a submit that left the form in place' do
    visit new_widget_path
    execute_script <<~JS
      const flavor = document.getElementById("widget_flavor")
      flavor.add(new Option("apple", "apple", true, true))
      addEventListener("turbo:submit-end", ({ detail }) => window.saved = detail.success)
      flavor.form.requestSubmit()
    JS
    page.document.synchronize { evaluate_script('window.saved') or raise Capybara::ElementNotFound }

    expect_dynamic_form_request { select 'fruit', from: 'Category' }

    assert_select 'Flavor', options: %w[apple banana cherry]
  end

  private

  # In one script, since Cuprite waits out the network after each action
  def submit_after_choosing_fruit
    execute_script <<~JS
      const category = document.getElementById("widget_category")
      category.value = "fruit"
      category.dispatchEvent(new Event("change", { bubbles: true }))
      category.form.requestSubmit()
    JS
  end

  def set_cookie(name, value) = page.driver.current_page.cookies.set(name:, value:)

  # Stands in for a custom select, like Tom Select: an input built beside the real select holds
  # focus, and choosing in it sets the select and fires its change.
  def choose_category_in_widget(category)
    execute_script <<~JS
      const widget = Object.assign(document.createElement("input"), { id: "category-widget" })
      document.getElementById("widget_category").after(widget)
      widget.focus()
    JS

    expect_dynamic_form_request do
      execute_script %(Object.assign(document.getElementById("widget_category"), { value: "#{category}" }).dispatchEvent(new Event("change", { bubbles: true })))
    end
  end
end
