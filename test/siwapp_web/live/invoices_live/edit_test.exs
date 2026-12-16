defmodule SiwappWeb.InvoicesLive.EditTest do
  # Not async: taxes are cached in the global :siwapp_cache
  use SiwappWeb.ConnCase

  import Phoenix.LiveViewTest
  import Siwapp.CommonsFixtures
  import Siwapp.InvoicesFixtures
  import Siwapp.SettingsFixtures

  alias Siwapp.Invoices
  alias Siwapp.Repo

  setup :register_and_log_in_user

  setup do
    series_fixture(%{name: "A-Series", code: "A-"})
    taxes_fixture(%{name: "VAT", value: 21})
    taxes_fixture(%{name: "RETENTION", value: -15})
    settings_fixture()

    Cachex.clear(:siwapp_cache)

    :ok
  end

  describe "new invoice" do
    test "saves the taxes selected for each item", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/invoices/new")

      render_change(view, "validate", %{
        "invoice" => %{
          "items" => %{"0" => %{"description" => "Item", "quantity" => "1"}},
          "items_sort" => ["0"]
        }
      })

      view
      |> element("#tag-list-0 li", "VAT")
      |> render_click()

      view
      |> form("#invoice-form", %{
        "invoice" => %{
          "name" => "Melissa",
          "issue_date" => Date.to_iso8601(Date.utc_today()),
          "items" => %{"0" => %{"virtual_unitary_cost" => "100"}}
        }
      })
      |> render_submit()

      assert [invoice] = Invoices.list()
      assert [item] = Repo.preload(invoice, items: :taxes).items
      assert Enum.map(item.taxes, & &1.name) == ["VAT"]
    end
  end

  describe "duplicated invoice" do
    setup do
      item = %{quantity: 2, unitary_cost: 10_000, taxes: ["VAT"]}

      %{invoice: invoice_fixture(%{items: [item]})}
    end

    test "removes a tax as the first interaction", %{conn: conn, invoice: invoice} do
      {:ok, view, _html} = live(conn, "/invoices/#{invoice.id}/new")

      view |> element(".tag-badge button") |> render_click()

      assert [item] = save_and_get_items(view, invoice)
      assert item.taxes == []
      assert {item.quantity, item.unitary_cost} == {2, 10_000}
    end

    test "adds a tax as the first interaction", %{conn: conn, invoice: invoice} do
      {:ok, view, _html} = live(conn, "/invoices/#{invoice.id}/new")

      view |> element("#tag-list-0 li", "RETENTION") |> render_click()

      assert [item] = save_and_get_items(view, invoice)
      assert item.taxes |> Enum.map(& &1.name) |> Enum.sort() == ["RETENTION", "VAT"]
      assert {item.quantity, item.unitary_cost} == {2, 10_000}
    end
  end

  defp save_and_get_items(view, original) do
    view |> form("#invoice-form") |> render_submit()

    assert [duplicated] = Enum.reject(Invoices.list(), &(&1.id == original.id))
    Repo.preload(duplicated, items: :taxes).items
  end
end
