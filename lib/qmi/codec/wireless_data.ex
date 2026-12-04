# SPDX-FileCopyrightText: 2021 Matt Ludwigs
# SPDX-FileCopyrightText: 2023 Frank Hunleth
# SPDX-FileCopyrightText: 2023 Liv Cella
# SPDX-FileCopyrightText: 2025 Jose Rodriguez
# SPDX-FileCopyrightText: 2026 James Harton
# SPDX-FileCopyrightText: 2026 Marc Lainez
#
# SPDX-License-Identifier: Apache-2.0
#
defmodule QMI.Codec.WirelessData do
  @moduledoc """
  Codec for making wireless data service requests
  """

  import Bitwise

  @event_report 0x0001
  @start_network_interface 0x0020
  @packet_service_status_ind 0x0022
  @create_profile 0x0027
  @modify_profile_settings 0x0028
  @get_profile_settings 0x002B
  @get_current_settings 0x002D
  @get_default_profile_number 0x0049
  @get_lte_attach_pdn_list 0x0094
  @bind_data_port 0x0089
  @sio_port_a2_mux_rmnet0 0x0E04

  # When a stat is configured to be reported but no data has been recorded
  # before the indication is sent, the value is `0xFFFFFFFF` which is treated as
  # a missing value in many other places in the specification. Using libqmi as a
  # reference we use this value to check if the value is missing.
  # https://gitlab.freedesktop.org/mobile-broadband/libqmi/-/blob/master/src/qmicli/qmicli-wds.c#L1068-1091
  @missing_stat_value 0xFFFFFFFF

  @typedoc """
  Options for whens starting a network interface

  * `:apn` - the name of our APN
  """
  @type start_network_interface_opt() ::
          {:apn, String.t()} | {:profile_3gpp_index, integer()} | {:ip_family, 4 | 6}

  @typedoc """
  Report from starting the network interface
  """
  @type start_network_report() :: %{packet_data_handle: non_neg_integer()}

  @typedoc """
  The type of reasons the call ended
  """
  @type call_end_reason_type() ::
          :unspecified
          | :mobile_ip
          | :internal
          | :call_manager_defined
          | :three_gpp_specification_defined
          | :ppp
          | :ehrpd
          | :ipv6
          | :handoff
          | {:unknown, non_neg_integer()}

  @typedoc """
  Name of the technology
  """
  @type tech_name() ::
          :cdma | :umts | :wlan_local_brkout | :iwlan_s2b | :epc | :embms | :modem_link_local

  @typedoc """
  The indication for a change in the current packet data connection status
  """
  @type packet_status_indication() :: %{
          name: :packet_status_indication,
          status: :disconnected | :connected | :suspended | :authenticating,
          reconfiguration_required: boolean(),
          call_end_reason: integer() | nil,
          call_end_reason_type: call_end_reason_type() | nil,
          ip_family: 4 | 6 | nil,
          tech_name: tech_name() | nil,
          bearer_id: integer() | nil,
          xlat_capable: boolean() | nil
        }

  @typedoc """
  The indication for the wireless data service's event report

  To configure what information is sent through this indication see
  `set_event_report/1`.
  """
  @type event_report_indication() :: %{
          required(:name) => :event_report_indication,
          optional(:tx_bytes) => integer(),
          optional(:rx_bytes) => integer(),
          optional(:tx_packets) => integer(),
          optional(:rx_packets) => integer(),
          optional(:tx_overflows) => integer(),
          optional(:rx_overflows) => integer(),
          optional(:tx_errors) => integer(),
          optional(:rx_errors) => integer(),
          optional(:tx_drops) => integer(),
          optional(:rx_drops) => integer()
        }

  @typedoc """
  PDP (Packet Data Protocol) type for the profile
  """
  @type pdp_type :: :ipv4 | :ppp | :ipv6 | :ipv4v6 | :unknown

  @typedoc """
  Authentication method for the profile
  """
  @type auth_method :: :none | :pap | :chap | :pap_or_chap | :unknown

  @typedoc """
  Profile settings returned by get_profile_settings
  """
  @type profile_settings :: %{
          optional(:apn) => String.t(),
          optional(:pdp_type) => pdp_type(),
          optional(:username) => String.t(),
          optional(:password) => String.t(),
          optional(:auth) => auth_method()
        }

  @doc """
  Send command to request the that the network interface starts to receive data
  """
  @spec start_network_interface([start_network_interface_opt()]) :: QMI.request()
  def start_network_interface(opts \\ []) do
    {tlvs, size} = make_tlvs(opts, [], 0)
    payload = [<<@start_network_interface::little-16, size::little-16>>, tlvs]

    %{service_id: 0x01, payload: payload, decode: &parse_start_network_interface_resp/1}
  end

  defp make_tlvs([], tlvs, size) do
    {tlvs, size}
  end

  defp make_tlvs([{:apn, apn} | rest], tlvs, size) do
    apn_size = byte_size(apn)
    new_size = size + 3 + apn_size
    new_tlvs = [tlvs, <<0x14, apn_size::little-16>>, apn]
    make_tlvs(rest, new_tlvs, new_size)
  end

  defp make_tlvs([{:profile_3gpp_index, profile_index} | rest], tlvs, size) do
    tlv = <<0x31, 0x01::little-16, profile_index>>
    make_tlvs(rest, [tlvs, tlv], size + byte_size(tlv))
  end

  defp make_tlvs([{:ip_family, family} | rest], tlvs, size) when family in [4, 6] do
    tlv = <<0x19, 0x01::little-16, family>>
    make_tlvs(rest, [tlvs, tlv], size + byte_size(tlv))
  end

  defp parse_start_network_interface_resp(
         <<@start_network_interface::little-16, size::little-16, tlvs::binary-size(size)>>
       ) do
    {:ok, parse_start_network_interface_tlvs(%{}, tlvs)}
  end

  defp parse_start_network_interface_resp(_other) do
    {:error, :unexpected_response}
  end

  defp parse_start_network_interface_tlvs(parsed, <<>>) do
    parsed
  end

  defp parse_start_network_interface_tlvs(
         parsed,
         <<0x01, 0x04, 0x00, packet_data_handle::little-32, rest::binary>>
       ) do
    parsed
    |> Map.put(:packet_data_handle, packet_data_handle)
    |> parse_start_network_interface_tlvs(rest)
  end

  defp parse_start_network_interface_tlvs(
         parsed,
         <<_type, length::little-16, _values::binary-size(length)-unit(8), rest::binary>>
       ) do
    parse_start_network_interface_tlvs(parsed, rest)
  end

  @doc """
  Try to parse an indication from the wireless data service
  """
  @spec parse_indication(binary()) ::
          {:ok, packet_status_indication() | event_report_indication()}
          | {:error, :invalid_indication}
  def parse_indication(
        <<@packet_service_status_ind::16-little, size::little-16, tlvs::binary-size(size)>>
      ) do
    result = parse_packet_status_indication(packet_status_indication_init(), tlvs)

    {:ok, result}
  end

  def parse_indication(<<@event_report::little-16, size::little-16, tlvs::binary-size(size)>>) do
    {:ok, parse_event_report_indication(%{name: :event_report_indication}, tlvs)}
  end

  def parse_indication(_other) do
    {:error, :invalid_indication}
  end

  defp packet_status_indication_init() do
    %{
      name: :packet_status_indication,
      status: nil,
      reconfiguration_required: nil,
      call_end_reason: nil,
      call_end_reason_type: nil,
      ip_family: nil,
      tech_name: nil,
      bearer_id: nil,
      xlat_capable: nil
    }
  end

  defp parse_packet_status_indication(indication, <<>>) do
    indication
  end

  defp parse_packet_status_indication(
         indication,
         <<0x01, 0x02, 0x00, connection_status, reconfig_required, rest::binary>>
       ) do
    indication
    |> Map.put(:status, parse_packet_status(connection_status))
    |> Map.put(:reconfiguration_required, reconfig_required == 1)
    |> parse_packet_status_indication(rest)
  end

  defp parse_packet_status_indication(
         indication,
         <<0x10, 0x02, 0x00, call_end_reason::little-16, rest::binary>>
       ) do
    indication
    |> Map.put(:call_end_reason, call_end_reason)
    |> parse_packet_status_indication(rest)
  end

  defp parse_packet_status_indication(
         indication,
         <<0x11, 0x04, 0x00, call_end_reason_type::little-16, call_end_reason::little-16,
           rest::binary>>
       ) do
    indication
    |> Map.put(:call_end_reason_type, parse_call_end_reason_type(call_end_reason_type))
    |> Map.put(:call_end_reason, call_end_reason)
    |> parse_packet_status_indication(rest)
  end

  defp parse_packet_status_indication(indication, <<0x12, 0x01, 0x00, ip_family, rest::binary>>) do
    indication
    |> Map.put(:ip_family, ip_family)
    |> parse_packet_status_indication(rest)
  end

  defp parse_packet_status_indication(
         indication,
         <<0x13, 0x02, 0x00, tech_name::little-16, rest::binary>>
       ) do
    indication
    |> Map.put(:tech_name, parse_tech_name(tech_name))
    |> parse_packet_status_indication(rest)
  end

  defp parse_packet_status_indication(indication, <<0x14, 0x01, 0x00, bearer_id, rest::binary>>) do
    indication
    |> Map.put(:bearer_id, bearer_id)
    |> parse_packet_status_indication(rest)
  end

  defp parse_packet_status_indication(
         indication,
         <<0x15, 0x01, 0x00, xlat_capable, rest::binary>>
       ) do
    indication
    |> Map.put(:xlat_capable, xlat_capable == 1)
    |> parse_packet_status_indication(rest)
  end

  defp parse_packet_status_indication(
         indication,
         <<_type, length::little-16, _values::binary-size(length), rest::binary>>
       ) do
    parse_packet_status_indication(indication, rest)
  end

  defp parse_packet_status(0x01), do: :disconnected
  defp parse_packet_status(0x02), do: :connected
  defp parse_packet_status(0x03), do: :suspended
  defp parse_packet_status(0x04), do: :authenticating

  defp parse_tech_name(0x8001), do: :cdma
  defp parse_tech_name(0x8004), do: :umts
  defp parse_tech_name(0x8020), do: :wlan_local_brkout
  defp parse_tech_name(0x8021), do: :iwlan_s2b
  defp parse_tech_name(0x8880), do: :epc
  defp parse_tech_name(0x8882), do: :embms
  defp parse_tech_name(0x8888), do: :modem_link_local

  defp parse_call_end_reason_type(0x00), do: :unspecified
  defp parse_call_end_reason_type(0x01), do: :mobile_ip
  defp parse_call_end_reason_type(0x02), do: :internal
  defp parse_call_end_reason_type(0x03), do: :call_manager_defined
  defp parse_call_end_reason_type(0x06), do: :three_gpp_specification_defined
  defp parse_call_end_reason_type(0x07), do: :ppp
  defp parse_call_end_reason_type(0x08), do: :ehrpd
  defp parse_call_end_reason_type(0x09), do: :ipv6
  defp parse_call_end_reason_type(0x0C), do: :handoff
  defp parse_call_end_reason_type(other), do: {:unknown, other}

  @spec parse_event_report_indication(event_report_indication(), binary()) ::
          event_report_indication()
  def parse_event_report_indication(event_report_indication, <<>>), do: event_report_indication

  def parse_event_report_indication(
        event_report_indication,
        <<0x10, 0x04::little-16, tx_packets_count::little-32, rest::binary>>
      ) do
    tx_packets = get_stat_value(tx_packets_count)

    event_report_indication
    |> Map.put(:tx_packets, tx_packets)
    |> parse_event_report_indication(rest)
  end

  def parse_event_report_indication(
        event_report_indication,
        <<0x11, 0x04::little-16, rx_packets_count::little-32, rest::binary>>
      ) do
    rx_packets = get_stat_value(rx_packets_count)

    event_report_indication
    |> Map.put(:rx_packets, rx_packets)
    |> parse_event_report_indication(rest)
  end

  def parse_event_report_indication(
        event_report_indication,
        <<0x12, 0x04::little-16, tx_error_count::little-32, rest::binary>>
      ) do
    tx_errors = get_stat_value(tx_error_count)

    event_report_indication
    |> Map.put(:tx_errors, tx_errors)
    |> parse_event_report_indication(rest)
  end

  def parse_event_report_indication(
        event_report_indication,
        <<0x13, 0x04::little-16, rx_error_count::little-32, rest::binary>>
      ) do
    rx_errors = get_stat_value(rx_error_count)

    event_report_indication
    |> Map.put(:rx_errors, rx_errors)
    |> parse_event_report_indication(rest)
  end

  def parse_event_report_indication(
        event_report_indication,
        <<0x14, 0x04::little-16, tx_overflow_count::little-32, rest::binary>>
      ) do
    tx_overflows = get_stat_value(tx_overflow_count)

    event_report_indication
    |> Map.put(:tx_overflows, tx_overflows)
    |> parse_event_report_indication(rest)
  end

  def parse_event_report_indication(
        event_report_indication,
        <<0x15, 0x04::little-16, rx_overflow_count::little-32, rest::binary>>
      ) do
    rx_overflows = get_stat_value(rx_overflow_count)

    event_report_indication
    |> Map.put(:rx_overflows, rx_overflows)
    |> parse_event_report_indication(rest)
  end

  def parse_event_report_indication(
        event_report_indication,
        <<0x19, 0x08::little-16, tx_byte_count::little-64, rest::binary>>
      ) do
    event_report_indication
    |> Map.put(:tx_bytes, tx_byte_count)
    |> parse_event_report_indication(rest)
  end

  def parse_event_report_indication(
        event_report_indication,
        <<0x1A, 0x08::little-16, rx_byte_count::little-64, rest::binary>>
      ) do
    event_report_indication
    |> Map.put(:rx_bytes, rx_byte_count)
    |> parse_event_report_indication(rest)
  end

  def parse_event_report_indication(
        event_report_indication,
        <<0x25, 0x04::little-16, tx_packets_dropped::little-32, rest::binary>>
      ) do
    tx_drops = get_stat_value(tx_packets_dropped)

    event_report_indication
    |> Map.put(:tx_drops, tx_drops)
    |> parse_event_report_indication(rest)
  end

  def parse_event_report_indication(
        event_report_indication,
        <<0x26, 0x04::little-16, rx_packets_dropped::little-32, rest::binary>>
      ) do
    rx_drops = get_stat_value(rx_packets_dropped)

    event_report_indication
    |> Map.put(:rx_drops, rx_drops)
    |> parse_event_report_indication(rest)
  end

  def parse_event_report_indication(
        event_report_indication,
        <<_type, length::little-16, _values::binary-size(length), rest::binary>>
      ) do
    parse_event_report_indication(event_report_indication, rest)
  end

  defp get_stat_value(value) when value == @missing_stat_value, do: 0
  defp get_stat_value(value), do: value

  @typedoc """
  IP family selector for WDS Get Current Settings

  * `4` - IPv4
  * `6` - IPv6
  """
  @type ip_family() :: 4 | 6

  @typedoc """
  Options for Get Current Settings

  * `:extended_mask` - 32-bit mask for Extended Requested Settings TLV (0x11). Defaults to 0xFFFFFFFF.
  * `:packet_data_handle` - integer PDH from Start Network Interface response (TLV 0x01).
  """
  @type get_current_settings_opt() ::
          {:extended_mask, non_neg_integer()} | {:packet_data_handle, non_neg_integer()}

  @typedoc """
  Complete current settings including network configuration
  """
  @type current_settings() :: %{
          # MTU settings
          optional(:ipv4_mtu) => non_neg_integer(),
          optional(:ipv6_mtu) => non_neg_integer(),
          # IPv4 configuration
          optional(:ipv4_address) => String.t(),
          optional(:ipv4_gateway) => String.t(),
          optional(:ipv4_subnet_mask) => String.t(),
          optional(:ipv4_primary_dns) => String.t(),
          optional(:ipv4_secondary_dns) => String.t(),
          # IPv6 configuration
          optional(:ipv6_address) => String.t(),
          optional(:ipv6_gateway) => String.t(),
          optional(:ipv6_prefix_length) => non_neg_integer(),
          optional(:ipv6_primary_dns) => String.t(),
          optional(:ipv6_secondary_dns) => String.t(),
          # Domain information
          optional(:domain_name_list) => [String.t()],
          # Connection info
          optional(:pcscf_address_using_pco) => String.t(),
          optional(:pcscf_domain_name_list) => [String.t()]
        }

  @doc """
  Build WDS Get Current Settings request. Defaults to IPv4 if no family given.

  The request includes:
  - TLV 0x10 (Requested Settings mask) set to all bits (0xFFFFFFFF) to get all available fields
  - TLV 0x19 (IP family) as 0x04 for IPv4 or 0x06 for IPv6
  """
  @spec get_current_settings(ip_family()) :: QMI.request()
  def get_current_settings(ip_family \\ 4), do: get_current_settings(ip_family, [])

  @doc """
  Build WDS Get Current Settings request with options similar a qmicli.

  Supported options:
  * `:extended_mask` - adds TLV 0x11 (Extended Requested Settings) with this mask
  * `:packet_data_handle` - adds TLV 0x01 (Packet Data Handle) with given PDH
  """
  @spec get_current_settings(ip_family(), [get_current_settings_opt()]) :: QMI.request()
  def get_current_settings(ip_family, opts) when ip_family in [4, 6] do
    req_mask = <<0x10, 0x04::little-16, 0xFF, 0xFF, 0xFF, 0xFF>>
    ext_mask = Keyword.get(opts, :extended_mask, 0xFFFF_FFFF)
    ext_tlv = <<0x11, 0x04::little-16, ext_mask::little-32>>
    family = if ip_family == 4, do: 0x04, else: 0x06
    family_tlv = <<0x19, 0x01::little-16, family>>

    tlv_pdh =
      case Keyword.get(opts, :packet_data_handle) do
        nil -> <<>>
        pdh when is_integer(pdh) and pdh >= 0 -> <<0x01, 0x04::little-16, pdh::little-32>>
      end

    tlvs = req_mask <> ext_tlv <> family_tlv <> tlv_pdh
    size = byte_size(tlvs)

    %{
      service_id: 0x01,
      payload: [<<@get_current_settings::little-16, size::little-16>>, tlvs],
      decode: &parse_get_current_settings_resp/1
    }
  end

  @doc false
  @spec parse_get_current_settings_resp(binary()) :: {:ok, current_settings()} | {:error, atom()}
  def parse_get_current_settings_resp(
        <<@get_current_settings::little-16, size::little-16, tlvs::binary-size(size)>>
      ) do
    {:ok, do_parse_get_current_settings_tlvs(%{}, tlvs)}
  end

  def parse_get_current_settings_resp(_), do: {:error, :unexpected_response}

  # QMI encodes IPv4 addresses as little-endian 32-bit integers.
  # The 4 bytes on the wire are in little-endian order, so we reverse
  # them to get the standard big-endian (network order) dotted-decimal.
  defp format_ipv4(a, b, c, d) do
    "#{d}.#{c}.#{b}.#{a}"
  end

  # Parse TLVs from Get Current Settings response
  # According to public references, IPv4/IPv6 MTU are exposed as MTU fields.
  # We support both possible TLV encodings commonly seen:
  # - 2-byte (little-16) MTU value
  # - 4-byte (little-32) MTU value
  defp do_parse_get_current_settings_tlvs(parsed, <<>>), do: parsed

  # IPv4 MTU (try 2-byte)
  defp do_parse_get_current_settings_tlvs(
         parsed,
         <<0x25, 0x02::little-16, mtu::little-16, rest::binary>>
       ) do
    parsed
    |> Map.put(:ipv4_mtu, mtu)
    |> do_parse_get_current_settings_tlvs(rest)
  end

  # IPv4 MTU (try 4-byte)
  defp do_parse_get_current_settings_tlvs(
         parsed,
         <<0x25, 0x04::little-16, mtu::little-32, rest::binary>>
       ) do
    parsed
    |> Map.put(:ipv4_mtu, mtu)
    |> do_parse_get_current_settings_tlvs(rest)
  end

  # IPv4 Address (TLV 0x1E)
  defp do_parse_get_current_settings_tlvs(
         parsed,
         <<0x1E, 0x04::little-16, a, b, c, d, rest::binary>>
       ) do
    ipv4_addr = format_ipv4(a, b, c, d)

    parsed
    |> Map.put(:ipv4_address, ipv4_addr)
    |> do_parse_get_current_settings_tlvs(rest)
  end

  # IPv4 Gateway Address (TLV 0x20)
  defp do_parse_get_current_settings_tlvs(
         parsed,
         <<0x20, 0x04::little-16, a, b, c, d, rest::binary>>
       ) do
    gateway = format_ipv4(a, b, c, d)

    parsed
    |> Map.put(:ipv4_gateway, gateway)
    |> do_parse_get_current_settings_tlvs(rest)
  end

  # IPv4 Subnet Mask (TLV 0x21)
  defp do_parse_get_current_settings_tlvs(
         parsed,
         <<0x21, 0x04::little-16, a, b, c, d, rest::binary>>
       ) do
    subnet_mask = format_ipv4(a, b, c, d)

    parsed
    |> Map.put(:ipv4_subnet_mask, subnet_mask)
    |> do_parse_get_current_settings_tlvs(rest)
  end

  # IPv4 DNS Primary (TLV 0x15)
  defp do_parse_get_current_settings_tlvs(
         parsed,
         <<0x15, 0x04::little-16, a, b, c, d, rest::binary>>
       ) do
    dns = format_ipv4(a, b, c, d)

    parsed
    |> Map.put(:ipv4_primary_dns, dns)
    |> do_parse_get_current_settings_tlvs(rest)
  end

  # IPv4 DNS Secondary (TLV 0x16)
  defp do_parse_get_current_settings_tlvs(
         parsed,
         <<0x16, 0x04::little-16, a, b, c, d, rest::binary>>
       ) do
    dns = format_ipv4(a, b, c, d)

    parsed
    |> Map.put(:ipv4_secondary_dns, dns)
    |> do_parse_get_current_settings_tlvs(rest)
  end

  # IPv6 MTU (try 2-byte)
  defp do_parse_get_current_settings_tlvs(
         parsed,
         <<0x24, 0x02::little-16, mtu::little-16, rest::binary>>
       ) do
    parsed
    |> Map.put(:ipv6_mtu, mtu)
    |> do_parse_get_current_settings_tlvs(rest)
  end

  # IPv6 MTU (try 4-byte)
  defp do_parse_get_current_settings_tlvs(
         parsed,
         <<0x24, 0x04::little-16, mtu::little-32, rest::binary>>
       ) do
    parsed
    |> Map.put(:ipv6_mtu, mtu)
    |> do_parse_get_current_settings_tlvs(rest)
  end

  # IPv6 Address (TLV 0x1A) - 16 bytes + 1 byte prefix length
  defp do_parse_get_current_settings_tlvs(
         parsed,
         <<0x1A, 0x11::little-16, addr::binary-size(16), prefix_len, rest::binary>>
       ) do
    ipv6_addr = format_ipv6_address(addr)

    parsed
    |> Map.put(:ipv6_address, ipv6_addr)
    |> Map.put(:ipv6_prefix_length, prefix_len)
    |> do_parse_get_current_settings_tlvs(rest)
  end

  # IPv6 Gateway Address (TLV 0x1C) - 16 bytes + 1 byte prefix length
  defp do_parse_get_current_settings_tlvs(
         parsed,
         <<0x1C, 0x11::little-16, addr::binary-size(16), _prefix_len, rest::binary>>
       ) do
    gateway = format_ipv6_address(addr)

    parsed
    |> Map.put(:ipv6_gateway, gateway)
    |> do_parse_get_current_settings_tlvs(rest)
  end

  # IPv6 DNS Primary (TLV 0x1E)
  defp do_parse_get_current_settings_tlvs(
         parsed,
         <<0x1E, 0x10::little-16, addr::binary-size(16), rest::binary>>
       ) do
    dns = format_ipv6_address(addr)

    parsed
    |> Map.put(:ipv6_primary_dns, dns)
    |> do_parse_get_current_settings_tlvs(rest)
  end

  # IPv6 DNS Secondary (TLV 0x20)
  defp do_parse_get_current_settings_tlvs(
         parsed,
         <<0x20, 0x10::little-16, addr::binary-size(16), rest::binary>>
       ) do
    dns = format_ipv6_address(addr)

    parsed
    |> Map.put(:ipv6_secondary_dns, dns)
    |> do_parse_get_current_settings_tlvs(rest)
  end

  # Generic MTU TLV seen on some modems (type 0x29). Treat as interface MTU and
  # populate both families if not already set.
  defp do_parse_get_current_settings_tlvs(
         parsed,
         <<0x29, 0x04::little-16, mtu::little-32, rest::binary>>
       ) do
    parsed
    |> Map.put(:ipv4_mtu, mtu)
    |> Map.put(:ipv6_mtu, mtu)
    |> do_parse_get_current_settings_tlvs(rest)
  end

  # Skip unknown TLVs
  defp do_parse_get_current_settings_tlvs(
         parsed,
         <<_type, len::little-16, _value::binary-size(len), rest::binary>>
       ) do
    do_parse_get_current_settings_tlvs(parsed, rest)
  end

  # Helper function to format IPv6 addresses
  defp format_ipv6_address(<<a::16, b::16, c::16, d::16, e::16, f::16, g::16, h::16>>) do
    :inet.ntoa({a, b, c, d, e, f, g, h}) |> to_string()
  end

  @typedoc """
  The type of measurement you are wanting to be reported

  * `:tx_bytes` - number of bytes transmitted
  * `:rx_bytes` - number of bytes received
  * `:tx_packets` - number of transmit packets sent without error
  * `:rx_packets` - number of packets received without error
  * `:tx_overflows` - number of packets dropped due to tx buffer
    overflowed (out of memory)
  * `:rx_overflows` - number of packets dropped due to rx buffer
    overflowed (out of memory)
  * `:tx_errors` - number of outgoing packets with framing errors
  * `:rx_errors` - number of incoming packets with framing errors
  * `:tx_drops` - number outgoing packets dropped
  * `:rx_drops` - number incoming packets dropped
  """
  @type statistic_measurement() ::
          :tx_bytes
          | :rx_bytes
          | :tx_packets
          | :rx_packets
          | :tx_overflows
          | :rx_overflows
          | :tx_errors
          | :rx_errors
          | :tx_drops
          | :rx_drops

  @typedoc """
  Options for the wireless data event report configuration

  * `:statistics_interval` - an interval in seconds on when to report statistics
    about transmit and receive operations
  * `:statistics` - list which statistic measurements to report

  For transmit and receive statistics, if no interval is provided the default is
  60 seconds. If the `:statistics` option is not provided it will default to
  `:all`. The report is only sent in the interval if there was a change in any
  of the statistics. So, if no changes took place the report will be skipped for
  an interval.

  To configure event report to not included any stats pass `:none` to
  the `:statistics` option.
  """
  @type event_report_opt() ::
          {:statistics_interval, non_neg_integer()}
          | {:statistics, [statistic_measurement()] | :all | :none}

  @doc """
  Request to set the wireless data services event report options
  """
  @spec set_event_report([event_report_opt()]) :: QMI.request()
  def set_event_report(opts \\ []) do
    tlvs = make_tlvs(opts)
    length = byte_size(tlvs)

    payload = [<<@event_report::little-16, length::little-16>>, tlvs]

    %{service_id: 0x01, payload: payload, decode: &parse_set_event_response/1}
  end

  defp make_tlvs(opts) do
    case opts[:statistics] do
      :none ->
        <<>>

      stats ->
        # if no stats are specified we will get them all
        default_stats = stats || :all
        interval = opts[:statistics_interval] || 60
        mask = statistics_mask(default_stats)

        <<0x11, 0x05::little-16, interval, mask::little-32>>
    end
  end

  @spec statistics_mask(:all | [statistic_measurement()]) :: non_neg_integer()
  def statistics_mask(:all) do
    0x03FF
  end

  def statistics_mask(stats) do
    for stat <- stats, reduce: 0 do
      mask ->
        stat_to_integer(stat) ||| mask
    end
  end

  @spec stat_to_integer(statistic_measurement()) :: 1 | 2 | 4 | 8 | 16 | 32 | 64 | 128 | 256 | 512
  def stat_to_integer(:tx_packets), do: 0x01
  def stat_to_integer(:rx_packets), do: 0x02
  def stat_to_integer(:tx_errors), do: 0x04
  def stat_to_integer(:rx_errors), do: 0x08
  def stat_to_integer(:tx_overflows), do: 0x10
  def stat_to_integer(:rx_overflows), do: 0x20
  def stat_to_integer(:tx_bytes), do: 0x40
  def stat_to_integer(:rx_bytes), do: 0x80
  def stat_to_integer(:tx_drops), do: 0x0100
  def stat_to_integer(:rx_drops), do: 0x0200

  defp parse_set_event_response(
         <<@event_report::little-16, size::little-16, _values::binary-size(size)>>
       ) do
    :ok
  end

  @typedoc """
  The profile technology type
  """
  @type profile_type() :: :profile_type_3gpp | :profile_type_3gpp2 | :profile_type_epc

  @typedoc """
  The profile settings

  * `:roaming_disallowed` - if using roaming is allowed or not
  * `:profile_type` - the profile type - see `profile_type()` type docs for more
    information
  * `:profile_name` - the name of the profile (a label, not the APN)
  * `:apn` - the Access Point Name string
  * `:username` - the username for authentication
  * `:password` - the password for authentication
  * `:pdp_type` - the PDP (Packet Data Protocol) type
  * `:auth_method` - the authentication method to use
  """
  @type profile_setting() ::
          {:roaming_disallowed, boolean()}
          | {:profile_type, profile_type()}
          | {:profile_name, String.t()}
          | {:apn, String.t()}
          | {:username, String.t()}
          | {:password, String.t()}
          | {:pdp_type, pdp_type()}
          | {:auth_method, auth_method()}

  @typedoc """
  Response from issuing a modify profile settings request
  """
  @type modify_profile_settings_response() :: %{extended_error_code: integer() | nil}

  @doc """
  Modify the QMI profile setting

  When providing the profile settings if `:profile_type` is not included this
  function will default to `:profile_type_3gpp`
  """
  @spec modify_profile_settings(profile_index :: integer(), [profile_setting()]) :: QMI.request()
  def modify_profile_settings(index, settings) do
    profile_type = settings[:profile_type] || :profile_type_3gpp
    settings = Keyword.put(settings, :profile_info, {index, profile_type})

    {tlvs, tlvs_byte_size} = make_modify_profile_settings_tlvs(settings, [], 0)

    %{
      service_id: 0x01,
      payload: [
        <<@modify_profile_settings::little-16, tlvs_byte_size::little-16>>,
        tlvs
      ],
      decode: &parse_modify_profile_settings_resp/1
    }
  end

  defp make_modify_profile_settings_tlvs([], encoded, total_size) do
    {encoded, total_size}
  end

  defp make_modify_profile_settings_tlvs(
         [{:profile_info, {profile_index, type}} | rest],
         encoded,
         size
       ) do
    type_byte = encode_profile_type(type)
    encoded_tlv = <<0x01, 0x02::little-16, type_byte, profile_index>>

    make_modify_profile_settings_tlvs(
      rest,
      encoded ++ [encoded_tlv],
      size + byte_size(encoded_tlv)
    )
  end

  defp make_modify_profile_settings_tlvs(
         [{:roaming_disallowed, disallowed?} | rest],
         encoded,
         size
       ) do
    disallowed_byte = if disallowed?, do: 0x01, else: 0x00

    tlvs = <<0x3E, 0x01::little-16, disallowed_byte>>

    make_modify_profile_settings_tlvs(rest, encoded ++ [tlvs], size + byte_size(tlvs))
  end

  # Profile name setting (TLV 0x10)
  defp make_modify_profile_settings_tlvs(
         [{:profile_name, name} | rest],
         encoded,
         size
       )
       when is_binary(name) do
    tlv = <<0x10, byte_size(name)::little-16, name::binary>>
    make_modify_profile_settings_tlvs(rest, encoded ++ [tlv], size + byte_size(tlv))
  end

  # APN setting (TLV 0x14)
  defp make_modify_profile_settings_tlvs(
         [{:apn, apn} | rest],
         encoded,
         size
       )
       when is_binary(apn) do
    apn_size = byte_size(apn)
    tlv = <<0x14, apn_size::little-16, apn::binary>>
    make_modify_profile_settings_tlvs(rest, encoded ++ [tlv], size + byte_size(tlv))
  end

  # PDP type setting (TLV 0x11)
  defp make_modify_profile_settings_tlvs(
         [{:pdp_type, pdp_type} | rest],
         encoded,
         size
       ) do
    pdp_byte = encode_pdp_type(pdp_type)
    tlv = <<0x11, 0x01::little-16, pdp_byte>>
    make_modify_profile_settings_tlvs(rest, encoded ++ [tlv], size + byte_size(tlv))
  end

  # Username setting (TLV 0x1B)
  defp make_modify_profile_settings_tlvs(
         [{:username, username} | rest],
         encoded,
         size
       )
       when is_binary(username) do
    username_size = byte_size(username)
    tlv = <<0x1B, username_size::little-16, username::binary>>
    make_modify_profile_settings_tlvs(rest, encoded ++ [tlv], size + byte_size(tlv))
  end

  # Password setting (TLV 0x1C)
  defp make_modify_profile_settings_tlvs(
         [{:password, password} | rest],
         encoded,
         size
       )
       when is_binary(password) do
    password_size = byte_size(password)
    tlv = <<0x1C, password_size::little-16, password::binary>>
    make_modify_profile_settings_tlvs(rest, encoded ++ [tlv], size + byte_size(tlv))
  end

  # Auth method setting (TLV 0x1D)
  defp make_modify_profile_settings_tlvs(
         [{:auth_method, auth_method} | rest],
         encoded,
         size
       ) do
    auth_byte = encode_auth_method(auth_method)
    tlv = <<0x1D, 0x01::little-16, auth_byte>>
    make_modify_profile_settings_tlvs(rest, encoded ++ [tlv], size + byte_size(tlv))
  end

  defp make_modify_profile_settings_tlvs([_unknown | rest], encoded, size) do
    make_modify_profile_settings_tlvs(rest, encoded, size)
  end

  defp encode_profile_type(:profile_type_3gpp), do: 0x00
  defp encode_profile_type(:profile_type_3gpp2), do: 0x01
  defp encode_profile_type(:profile_type_epc), do: 0x02

  defp encode_pdp_type(:ipv4), do: 0x00
  defp encode_pdp_type(:ppp), do: 0x01
  defp encode_pdp_type(:ipv6), do: 0x02
  defp encode_pdp_type(:ipv4v6), do: 0x03

  defp encode_auth_method(:none), do: 0x00
  defp encode_auth_method(:pap), do: 0x01
  defp encode_auth_method(:chap), do: 0x02
  defp encode_auth_method(:pap_or_chap), do: 0x03

  defp parse_modify_profile_settings_resp(
         <<@modify_profile_settings::little-16, size::little-16, values::binary-size(size)>>
       ) do
    result = parse_profile_settings_resp_tlvs(values, %{extended_error_code: nil})
    {:ok, result}
  end

  defp parse_profile_settings_resp_tlvs(<<>>, parsed) do
    parsed
  end

  defp parse_profile_settings_resp_tlvs(<<0>>, parsed) do
    parsed
  end

  defp parse_profile_settings_resp_tlvs(
         <<0xE0, 0x02::little-16, code::little-16, rest::binary>>,
         parsed
       ) do
    parsed = Map.put(parsed, :extended_error_code, code)

    parse_profile_settings_resp_tlvs(rest, parsed)
  end

  defp parse_profile_settings_resp_tlvs(
         <<_type, len::little, _value::binary-size(len), rest::binary>>,
         parsed
       ) do
    parse_profile_settings_resp_tlvs(rest, parsed)
  end

  @doc """
  Get settings for a specific profile.

  ## Examples

      iex> get_profile_settings(3, :profile_type_3gpp)
      %{service_id: 1, payload: [...], decode: ...}

  This builds a QMI request map that you can send with your
  QMI transport (`QMI.call/2` or equivalent).
  """
  @spec get_profile_settings(integer(), profile_type()) :: QMI.request()
  def get_profile_settings(index, type \\ :profile_type_3gpp) do
    type_byte = encode_profile_type(type)
    # TLV 0x01: profile info (type + index)
    tlv = <<0x01, 0x02::little-16, type_byte, index>>
    size = byte_size(tlv)

    %{
      service_id: 0x01,
      payload: [
        <<@get_profile_settings::little-16, size::little-16>>,
        tlv
      ],
      decode: &parse_get_profile_settings_resp/1
    }
  end

  # --- Profile settings parsing ---

  defp parse_get_profile_settings_resp(
         <<@get_profile_settings::little-16, size::little-16, values::binary-size(size)>>
       ) do
    {:ok, parse_profile_settings_tlvs(values, %{})}
  end

  defp parse_get_profile_settings_resp(_), do: {:error, :unexpected_response}

  defp parse_profile_settings_tlvs(<<>>, parsed), do: parsed

  # Profile name (0x10)
  defp parse_profile_settings_tlvs(
         <<0x10, len::little-16, name::binary-size(len), rest::binary>>,
         parsed
       ) do
    parse_profile_settings_tlvs(rest, Map.put(parsed, :profile_name, name))
  end

  # APN (0x14)
  defp parse_profile_settings_tlvs(
         <<0x14, len::little-16, apn::binary-size(len), rest::binary>>,
         parsed
       ) do
    parse_profile_settings_tlvs(rest, Map.put(parsed, :apn, apn))
  end

  # PDP type (0x11)
  defp parse_profile_settings_tlvs(
         <<0x11, 0x01::little-16, pdp_type, rest::binary>>,
         parsed
       ) do
    pdp =
      case pdp_type do
        0x00 -> :ipv4
        0x01 -> :ppp
        0x02 -> :ipv6
        0x03 -> :ipv4v6
        _ -> :unknown
      end

    parse_profile_settings_tlvs(rest, Map.put(parsed, :pdp_type, pdp))
  end

  # Username (0x1B)
  defp parse_profile_settings_tlvs(
         <<0x1B, len::little-16, user::binary-size(len), rest::binary>>,
         parsed
       ) do
    parse_profile_settings_tlvs(rest, Map.put(parsed, :username, user))
  end

  # Password (0x1C)
  defp parse_profile_settings_tlvs(
         <<0x1C, len::little-16, pass::binary-size(len), rest::binary>>,
         parsed
       ) do
    parse_profile_settings_tlvs(rest, Map.put(parsed, :password, pass))
  end

  # Auth (0x1D)
  defp parse_profile_settings_tlvs(
         <<0x1D, 0x01::little-16, auth, rest::binary>>,
         parsed
       ) do
    method =
      case auth do
        0x00 -> :none
        0x01 -> :pap
        0x02 -> :chap
        0x03 -> :pap_or_chap
        _ -> :unknown
      end

    parse_profile_settings_tlvs(rest, Map.put(parsed, :auth_method, method))
  end

  # Roaming disallowed flag (0x3E)
  defp parse_profile_settings_tlvs(
         <<0x3E, 0x01::little-16, disallowed, rest::binary>>,
         parsed
       ) do
    parse_profile_settings_tlvs(rest, Map.put(parsed, :roaming_disallowed, disallowed != 0))
  end

  # Skip unknown TLVs
  defp parse_profile_settings_tlvs(
         <<_t, len::little-16, _v::binary-size(len), rest::binary>>,
         parsed
       ) do
    parse_profile_settings_tlvs(rest, parsed)
  end

  @doc """
  Create a profile with the given settings

  The modem picks the index, which the response returns. `:profile_type`
  defaults to `:profile_type_3gpp`.
  """
  @spec create_profile([profile_setting()]) :: QMI.request()
  def create_profile(settings) do
    profile_type = settings[:profile_type] || :profile_type_3gpp
    type_tlv = <<0x01, 0x01::little-16, encode_profile_type(profile_type)>>

    {tlvs, tlvs_size} =
      settings
      |> Keyword.drop([:profile_type, :profile_info])
      |> make_modify_profile_settings_tlvs([type_tlv], byte_size(type_tlv))

    %{
      service_id: 0x01,
      payload: [<<@create_profile::little-16, tlvs_size::little-16>>, tlvs],
      decode: &parse_create_profile_resp/1
    }
  end

  defp parse_create_profile_resp(
         <<@create_profile::little-16, size::little-16, tlvs::binary-size(size)>>
       ) do
    case find_tlv(tlvs, 0x01) do
      <<_type, index>> -> {:ok, %{index: index}}
      _ -> {:error, :unexpected_response}
    end
  end

  defp parse_create_profile_resp(_), do: {:error, :unexpected_response}

  @doc """
  Get the modem's default profile index for a profile type

  The default profile is the one the modem uses for data calls that do not
  name a profile.
  """
  @spec get_default_profile_number(profile_type()) :: QMI.request()
  def get_default_profile_number(profile_type \\ :profile_type_3gpp) do
    # Profile family 0x00: embedded (the modem's own data calls)
    tlv = <<0x01, 0x02::little-16, encode_profile_type(profile_type), 0x00>>

    %{
      service_id: 0x01,
      payload: [<<@get_default_profile_number::little-16, byte_size(tlv)::little-16>>, tlv],
      decode: &parse_get_default_profile_number_resp/1
    }
  end

  defp parse_get_default_profile_number_resp(
         <<@get_default_profile_number::little-16, size::little-16, tlvs::binary-size(size)>>
       ) do
    case find_tlv(tlvs, 0x01) do
      <<index>> -> {:ok, index}
      _ -> {:error, :unexpected_response}
    end
  end

  defp parse_get_default_profile_number_resp(_), do: {:error, :unexpected_response}

  @doc """
  Get the profile indexes the modem uses for the LTE initial attach

  On LTE the attach brings up the default bearer with the settings of the
  first profile of this list.
  """
  @spec get_lte_attach_pdn_list() :: QMI.request()
  def get_lte_attach_pdn_list() do
    %{
      service_id: 0x01,
      payload: <<@get_lte_attach_pdn_list::little-16, 0x00::little-16>>,
      decode: &parse_get_lte_attach_pdn_list_resp/1
    }
  end

  defp parse_get_lte_attach_pdn_list_resp(
         <<@get_lte_attach_pdn_list::little-16, size::little-16, tlvs::binary-size(size)>>
       ) do
    case find_tlv(tlvs, 0x10) do
      <<count, indexes::binary-size(count * 2), _::binary>> ->
        {:ok, for(<<index::little-16 <- indexes>>, do: index)}

      _ ->
        {:ok, []}
    end
  end

  defp parse_get_lte_attach_pdn_list_resp(_), do: {:error, :unexpected_response}

  @typedoc """
  A data port on the modem side

  * `{:a2_mux_rmnet, n}` - channel `n` (0-7) of the A2/BAM DMUX, the data path
    of Qualcomm SoCs with an integrated modem (the `bam-dmux` driver's `wwanN`)
  """
  @type data_port() :: {:a2_mux_rmnet, 0..7}

  @doc """
  Bind this wireless data client to a data port

  Integrated modems with several data channels need the client bound to the
  channel the host uses before starting a network interface.
  """
  @spec bind_data_port(data_port()) :: QMI.request()
  def bind_data_port({:a2_mux_rmnet, channel}) when channel in 0..7 do
    sio_port = @sio_port_a2_mux_rmnet0 + channel

    %{
      service_id: 0x01,
      payload:
        <<@bind_data_port::little-16, 0x05::little-16, 0x01, 0x02::little-16,
          sio_port::little-16>>,
      decode: fn _ -> :ok end
    }
  end

  defp find_tlv(<<type, len::little-16, value::binary-size(len), _::binary>>, type), do: value

  defp find_tlv(<<_type, len::little-16, _value::binary-size(len), rest::binary>>, type),
    do: find_tlv(rest, type)

  defp find_tlv(_, _type), do: nil
end
