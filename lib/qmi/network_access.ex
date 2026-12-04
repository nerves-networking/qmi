# SPDX-FileCopyrightText: 2021 Frank Hunleth
# SPDX-FileCopyrightText: 2021 Matt Ludwigs
# SPDX-FileCopyrightText: 2026 James Harton
#
# SPDX-License-Identifier: Apache-2.0
#
defmodule QMI.NetworkAccess do
  @moduledoc """
  Provides commands related to network access
  """
  alias QMI.Codec

  @doc """
  Get the current signal strength
  """
  @spec get_signal_strength(QMI.name()) ::
          {:ok, Codec.NetworkAccess.signal_strength_report()} | {:error, atom()}
  def get_signal_strength(qmi) do
    Codec.NetworkAccess.get_signal_strength()
    |> QMI.call(qmi)
  end

  @doc """
  Get the current location info
  """
  @spec get_cell_location_info(QMI.name()) ::
          {:ok, Codec.NetworkAccess.get_cell_location_info()} | {:error, atom()}
  def get_cell_location_info(qmi) do
    Codec.NetworkAccess.get_cell_location_info()
    |> QMI.call(qmi)
  end

  @doc """
  Get the sys info
  """
  @spec get_sys_info(QMI.name()) ::
          {:ok, Codec.NetworkAccess.get_sys_info()} | {:error, atom()}
  def get_sys_info(qmi) do
    Codec.NetworkAccess.get_sys_info()
    |> QMI.call(qmi)
  end

  @doc """
  Get the home network of the device

  This returns the MCC, MNC, and service provider for the network.
  """
  @spec get_home_network(QMI.name()) ::
          {:ok, Codec.NetworkAccess.home_network_report()} | {:error, atom()}
  def get_home_network(qmi) do
    Codec.NetworkAccess.get_home_network()
    |> QMI.call(qmi)
  end

  @doc """
  Get the current serving system

  The result has the same form as the serving system indication.
  """
  @spec get_serving_system(QMI.name()) ::
          {:ok, Codec.NetworkAccess.serving_system_indication()} | {:error, atom()}
  def get_serving_system(qmi) do
    Codec.NetworkAccess.get_serving_system()
    |> QMI.call(qmi)
  end

  @spec get_rf_band_info(QMI.name()) ::
          {:ok, [Codec.NetworkAccess.rf_band_information()]} | {:error, atom()}
  def get_rf_band_info(qmi) do
    Codec.NetworkAccess.get_rf_band_info()
    |> QMI.call(qmi)
  end

  @doc """
  Get the system selection preferences
  """
  @spec get_system_selection_preference(QMI.name()) ::
          {:ok, Codec.NetworkAccess.get_system_selection_preference_response()} | {:error, atom()}
  def get_system_selection_preference(qmi) do
    Codec.NetworkAccess.get_system_selection_preference()
    |> QMI.call(qmi)
  end

  @doc """
  Set the system selection preferences
  """
  @spec set_system_selection_preference(QMI.name(), [
          Codec.NetworkAccess.set_system_selection_preference_opt()
        ]) :: :ok | {:error, atom()}
  def set_system_selection_preference(qmi, opts \\ []) do
    opts
    |> Codec.NetworkAccess.set_system_selection_preference()
    |> QMI.call(qmi)
  end
end
