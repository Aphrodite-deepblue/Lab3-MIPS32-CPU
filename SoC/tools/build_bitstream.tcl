# Vivado 2018.3 Batch Build Script for MiniMIPS32_Lite SoC
# Usage: vivado -mode batch -source build_bitstream.tcl -tclargs <xpr_path> <inst_coe> <data_coe> <out_bit> <rpt_prefix>

set xpr_path   [file normalize [lindex $argv 0]]
set inst_coe   [file normalize [lindex $argv 1]]
set data_coe   [file normalize [lindex $argv 2]]
set out_bit    [file normalize [lindex $argv 3]]
set rpt_prefix [lindex $argv 4]

puts "=== Opening Project: $xpr_path ==="
open_project $xpr_path

# Ensure CG-FPGA IP repository path is set
set_property ip_repo_paths [list "K:/Digital_Design/Labs/cg_fpga_2018_1_4"] [current_project]
update_ip_catalog -rebuild

# Set Global synthesis mode for inst_rom and data_ram (critical for BD module reference!)
if {[get_property generate_synth_checkpoint [get_files inst_rom.xci]] != 0} {
    set_property generate_synth_checkpoint 0 [get_files inst_rom.xci]
}
if {[get_property generate_synth_checkpoint [get_files data_ram.xci]] != 0} {
    set_property generate_synth_checkpoint 0 [get_files data_ram.xci]
}

# Load COE files into inst_rom and data_ram
puts "=== Loading inst_rom COE: $inst_coe ==="
set_property -dict [list CONFIG.coefficient_file $inst_coe] [get_ips inst_rom]
reset_target all [get_files inst_rom.xci]
generate_target all [get_files inst_rom.xci]

puts "=== Loading data_ram COE: $data_coe ==="
set_property -dict [list CONFIG.coefficient_file $data_coe] [get_ips data_ram]
reset_target all [get_files data_ram.xci]
generate_target all [get_files data_ram.xci]

# Ensure design_1.bd and design_1_wrapper.v are in sources_1 and up-to-date
set proj_dir [get_property DIRECTORY [current_project]]
set bd_file  "$proj_dir/MiniMIPS32_Lite_FullSyS.srcs/sources_1/bd/design_1/design_1.bd"
set wrap_file "$proj_dir/MiniMIPS32_Lite_FullSyS.srcs/sources_1/bd/design_1/hdl/design_1_wrapper.v"

if {[get_files -quiet design_1.bd] eq ""} {
    puts "=== Adding existing design_1.bd to project ==="
    add_files -norecurse $bd_file
}
if {[get_files -quiet design_1_wrapper.v] eq ""} {
    puts "=== Adding design_1_wrapper.v to project ==="
    add_files -norecurse $wrap_file
}

update_compile_order -fileset sources_1
open_bd_design $bd_file

# Populate design_1 if empty (cg_fpga_0 + clk_wiz_0 @ 50MHz + top_0)
if {[llength [get_bd_cells -quiet]] == 0} {
    puts "=== Populating design_1 Block Design (cg_fpga_0 + clk_wiz_0 + top_0) ==="
    set DDR_0 [create_bd_intf_port -mode Master -vlnv xilinx.com:interface:ddrx_rtl:1.0 DDR_0]
    set FIXED_IO_0 [create_bd_intf_port -mode Master -vlnv xilinx.com:display_processing_system7:fixedio_rtl:1.0 FIXED_IO_0]

    set cg_fpga_0 [create_bd_cell -type ip -vlnv educg.net:user:cg_fpga:1.4 cg_fpga_0]
    set clk_wiz_0 [create_bd_cell -type ip -vlnv xilinx.com:ip:clk_wiz:6.0 clk_wiz_0]
    set_property -dict [list \
        CONFIG.CLKOUT1_REQUESTED_OUT_FREQ {50.000} \
        CONFIG.RESET_PORT {resetn} \
        CONFIG.RESET_TYPE {ACTIVE_LOW} \
    ] $clk_wiz_0
    set top_0 [create_bd_cell -type module -reference top top_0]

    connect_bd_intf_net -intf_net cg_fpga_0_DDR [get_bd_intf_ports DDR_0] [get_bd_intf_pins cg_fpga_0/DDR]
    connect_bd_intf_net -intf_net cg_fpga_0_FIXED_IO [get_bd_intf_ports FIXED_IO_0] [get_bd_intf_pins cg_fpga_0/FIXED_IO]

    connect_bd_net -net cg_fpga_0_btn       [get_bd_pins cg_fpga_0/btn]       [get_bd_pins top_0/btn]
    connect_bd_net -net cg_fpga_0_btn_rst   [get_bd_pins cg_fpga_0/btn_rst]   [get_bd_pins clk_wiz_0/resetn]
    connect_bd_net -net cg_fpga_0_clk_100M  [get_bd_pins cg_fpga_0/clk_100M]  [get_bd_pins clk_wiz_0/clk_in1]
    connect_bd_net -net cg_fpga_0_gpio_sw_1 [get_bd_pins cg_fpga_0/gpio_sw_1] [get_bd_pins top_0/sw_1]
    connect_bd_net -net cg_fpga_0_gpio_sw_2 [get_bd_pins cg_fpga_0/gpio_sw_2] [get_bd_pins top_0/sw_2]
    connect_bd_net -net cg_fpga_0_tx_0      [get_bd_pins cg_fpga_0/tx_0]      [get_bd_pins top_0/rxd]
    connect_bd_net -net clk_wiz_0_clk_out1  [get_bd_pins clk_wiz_0/clk_out1]  [get_bd_pins top_0/clk]
    connect_bd_net -net clk_wiz_0_locked    [get_bd_pins clk_wiz_0/locked]    [get_bd_pins top_0/locked]
    connect_bd_net -net top_0_led           [get_bd_pins cg_fpga_0/gpio_led]  [get_bd_pins top_0/led]
    connect_bd_net -net top_0_seg_cs        [get_bd_pins cg_fpga_0/seg_cs]    [get_bd_pins top_0/seg_cs]
    connect_bd_net -net top_0_seg_data      [get_bd_pins cg_fpga_0/seg_data]  [get_bd_pins top_0/seg_data]
    connect_bd_net -net top_0_txd           [get_bd_pins cg_fpga_0/rx_0]      [get_bd_pins top_0/txd]
} else {
    catch { update_module_reference [get_bd_cells top_0] }
}

validate_bd_design -force
save_bd_design
set_property synth_checkpoint_mode None [get_files $bd_file]
reset_target all [get_files $bd_file]
generate_target all [get_files $bd_file]
make_wrapper -files [get_files $bd_file] -top -force

set_property top design_1_wrapper [current_fileset]
update_compile_order -fileset sources_1

# Run Synthesis
puts "=== Running Synthesis ==="
reset_run synth_1
launch_runs synth_1 -jobs 8
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] != "100%"} {
    puts "ERROR: Synthesis failed!"
    exit 1
}

# Run Implementation + Write Bitstream (enable phys_opt_design for clean 50MHz timing closure)
puts "=== Running Implementation & Bitstream Generation ==="
set_property STEPS.PHYS_OPT_DESIGN.IS_ENABLED true [get_runs impl_1]
reset_run impl_1
launch_runs impl_1 -to_step write_bitstream -jobs 8
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] != "100%"} {
    puts "ERROR: Implementation/Bitstream failed!"
    exit 1
}

# Open implemented design and dump timing & utilization reports
open_run impl_1
set out_dir [file dirname $out_bit]
file mkdir $out_dir
report_timing_summary -file "$out_dir/${rpt_prefix}_timing.rpt"
report_utilization    -file "$out_dir/${rpt_prefix}_utilization.rpt"

# Copy generated bitstream
set gen_bit "$proj_dir/MiniMIPS32_Lite_FullSyS.runs/impl_1/design_1_wrapper.bit"
file copy -force $gen_bit $out_bit
puts "=== SUCCESS! Bitstream exported to: $out_bit ==="
close_project
exit 0
