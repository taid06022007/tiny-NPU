# ProcessDesignKit — Thư viện Công nghệ FreePDK45 (45nm) cho Synthesis & Gate-Level Simulation

## 1. Nguồn gốc Repository
Thư mục này chứa bộ thư viện công nghệ **FreePDK45 (CMOS 45nm)** kết hợp thư viện cổng logic chuẩn **NanGate Open Cell Library**, được lấy từ dự án mã nguồn mở:
- Nguồn gốc: [mflowgen/freepdk-45nm](https://github.com/mflowgen/freepdk-45nm)

Bản trong repo này đã được **tinh gọn tối đa** (chỉ ~19.7 MB), lược bỏ toàn bộ phần thiết kế vật lý (Physical/P&R/Layout/DRC/LVS) và các file thừa để tập trung hoàn toàn vào luồng **RTL → Tổng hợp mạch (Synthesis) → Mô phỏng mức cổng (Gate-Level Simulation)**.

---

## 2. Mục đích sử dụng
Cung cấp đầy đủ thư viện Standard Cell 45nm để:
1. **Tổng hợp mạch (Synthesis):** Chuyển mã RTL Verilog (`tiny_npu_sram_macro`) thành mạch cổng logic (**Gate-Level Netlist**) kèm file độ trễ (`.sdf`) bằng **Cadence Genus** hoặc **Yosys** (miễn phí).
2. **Mô phỏng mức cổng (Gate-Level Simulation — GLS):** Chạy lại testbench trực tiếp trên Gate-Level Netlist sau tổng hợp bằng **Cadence Xcelium**, **ModelSim / QuestaSim**, **Icarus Verilog** hoặc **Vivado Simulator (`xsim`)**.

*(Lưu ý: Vivado Synthesis chỉ tổng hợp cho FPGA nên không dùng `.lib` ASIC; nếu không có Cadence Genus, bạn có thể dùng **Yosys** mã nguồn mở đọc thẳng `stdcells.lib` để tạo Gate-Level Netlist rồi chạy GLS trên ModelSim / Icarus / Vivado `xsim`.)*

---

## 3. Giới thiệu các đuôi file có trong thư mục

```text
ProcessDesignKit/
├── README.md              # Tài liệu hướng dẫn này
├── pdk_env.sh             # Script nạp sẵn đường dẫn PDK cho terminal (bash/zsh)
├── pdk_setup.tcl          # Script nạp sẵn đường dẫn PDK cho Cadence Genus / OpenSTA
├── stdcells.f             # Filelist trỏ tới stdcells.v cho Gate-Level Simulation
└── freepdk-45nm/
    ├── stdcells.lib       # Liberty — Typical corner (TT, 1.10V, 25°C)
    ├── stdcells-wc.lib    # Liberty — Worst-case / Slow corner (SS, 0.95V, 125°C)
    ├── stdcells-bc.lib    # Liberty — Best-case / Fast corner (FF, 1.25V, 0°C)
    ├── stdcells.v         # Mô hình Verilog-2001 của Standard Cell (Gate-Level Simulation)
    └── README.md          # Ghi chú bản quyền gốc từ mflowgen/freepdk-45nm
```

### Ý nghĩa từng đuôi file & Mối liên hệ mật thiết giữa chúng

Hai loại file cốt lõi **`.lib`** và **`.v`** (cùng file **`.sdf`** sinh ra ở giữa) **liên quan mật thiết với nhau** vì cùng mô tả **cùng một bộ cổng logic chuẩn NanGate 45nm** (`AND2_X1`, `NAND2_X1`, `DFF_X1`, `MUX2_X1`...):

1. **`.lib` (Liberty Timing & Power Library)** — `stdcells.lib`, `stdcells-wc.lib`, `stdcells-bc.lib`
   - **Để làm gì:** Mô tả chức năng, độ trễ (delay), thời gian setup/hold và công suất của từng cổng logic ở 3 góc hoạt động:
     - `stdcells.lib` (*Typical* — 1.10V, 25°C): tổng hợp điển hình.
     - `stdcells-wc.lib` (*Worst-case / Slow* — 0.95V, 125°C): kiểm tra **Setup timing** (trường hợp chậm nhất).
     - `stdcells-bc.lib` (*Best-case / Fast* — 1.25V, 0°C): kiểm tra **Hold timing** (trường hợp nhanh nhất).
   - **Dùng ở bước:** Tổng hợp mạch (Synthesis) và Phân tích thời gian tĩnh (STA).
   - **Đầu ra tạo thành:** Công cụ tổng hợp đọc `.lib` để ánh xạ RTL thành **Gate-Level Netlist (`.v`)** và xuất ra file độ trễ **`.sdf`**.

2. **`.v` (Verilog Standard Cell Model)** — `stdcells.v`
   - **Để làm gì:** Mô tả hành vi logic và kiểm tra timing (`specify`, `$setuphold`) của từng cổng logic bằng Verilog-2001 chuẩn.
   - **Dùng ở bước:** **Gate-Level Simulation (GLS)**.
   - **Liên hệ trực tiếp với `.lib`:** Gate-Level Netlist sinh ra từ `.lib` chỉ gọi tên các cổng (ví dụ `NAND2_X1`, `DFF_X1`). Trình mô phỏng bắt buộc phải nạp `stdcells.v` (khớp tuyệt đối tên cell và tên chân với `.lib`) — và nạp thêm `.sdf` nếu muốn mô phỏng có độ trễ thực — thì mới chạy mô phỏng được.

3. **Các file cấu hình hỗ trợ (`.sh`, `.tcl`, `.f`)**
   - **`pdk_env.sh`**: Chạy `source ProcessDesignKit/pdk_env.sh` để tự động tạo biến đường dẫn `$PDK_LIB_TYP`, `$PDK_LIB_WC`, `$PDK_LIB_BC`, `$PDK_STDCELL_V`.
   - **`pdk_setup.tcl`**: Gọi `source "../../ProcessDesignKit/pdk_setup.tcl"` trong script TCL của Cadence Genus để nạp đường dẫn tự động mà không cần sửa cứng theo máy.
   - **`stdcells.f`**: Filelist trỏ sẵn tới `freepdk-45nm/stdcells.v`.

---

## 4. Cách sử dụng nhanh

### Bước 1: Nạp biến đường dẫn
```bash
# Từ thư mục gốc tiny-NPU (Linux / WSL):
source ProcessDesignKit/pdk_env.sh
```

### Bước 2: Tổng hợp RTL → Gate-Level Netlist (dùng `.lib`)
- **Với Cadence Genus (script `.tcl`):**
  ```tcl
  source "../../ProcessDesignKit/pdk_setup.tcl"
  read_libs $PDK_LIB_TYP
  # Đọc RTL, ràng buộc .sdc, chạy syn_generic -> syn_map -> syn_opt
  write_hdl > outputs/gemm_top_netlist.v
  write_sdf -timescale ns -nonegchecks > outputs/gemm_top.sdf
  ```
- **Với Yosys (mã nguồn mở, miễn phí):**
  ```bash
  source ProcessDesignKit/pdk_env.sh
  yosys -p "
    read_verilog -I tiny_npu_sram_macro/rtl/pkg ...
    hierarchy -check -top gemm_top
    proc; opt; fsm; opt; memory; opt; techmap; opt
    dfflibmap -liberty $PDK_LIB_TYP
    abc -liberty $PDK_LIB_TYP
    clean
    write_verilog -noattr outputs/gemm_top_netlist.v
  "
  ```

### Bước 3: Chạy Gate-Level Simulation (dùng `stdcells.v`)
*(Luôn truyền `-timescale 1ns/1ps` vì `stdcells.v` không khai báo sẵn timescale. Nên chạy Zero-Delay kiểm tra đúng logic trước, rồi mới nạp `.sdf` để kiểm tra timing.)*

- **Cadence Xcelium:**
  ```bash
  source ProcessDesignKit/pdk_env.sh
  # Zero-delay GLS:
  xrun -64bit -clean -timescale 1ns/1ps -nospecify -notimingchecks \
      "$PDK_STDCELL_V" path/to/sram_macros/*.v outputs/gemm_top_netlist.v tb_gemm_sram.v
  # Timing GLS (có file .sdf):
  xrun -64bit -clean -timescale 1ns/1ps -sdf_cmd_file sdf.cmd \
      "$PDK_STDCELL_V" path/to/sram_macros/*.v outputs/gemm_top_netlist.v tb_gemm_sram.v
  ```
- **ModelSim / QuestaSim:**
  ```bash
  source ProcessDesignKit/pdk_env.sh
  vlib work
  vlog -timescale 1ns/1ps "$PDK_STDCELL_V" path/to/sram_macros/*.v outputs/gemm_top_netlist.v tb_gemm_sram.v
  # Zero-delay GLS:
  vsim -c -t 1ps +nospecify +notimingchecks tb_gemm_sram -do "run -all; quit"
  # Timing GLS (có file .sdf):
  vsim -c -t 1ps -sdftyp /tb_gemm_sram/u_dut=outputs/gemm_top.sdf tb_gemm_sram -do "run -all; quit"
  ```
- **Icarus Verilog (miễn phí):**
  ```bash
  source ProcessDesignKit/pdk_env.sh
  iverilog -g2005 -o sim_gls "$PDK_STDCELL_V" path/to/sram_macros/*.v outputs/gemm_top_netlist.v tb_gemm_sram.v
  vvp sim_gls
  ```
- **Vivado Simulator (`xsim`):**
  ```bash
  source ProcessDesignKit/pdk_env.sh
  xvlog "$PDK_STDCELL_V" path/to/sram_macros/*.v outputs/gemm_top_netlist.v tb_gemm_sram.v
  xelab -timescale 1ns/1ps -nospecify -notimingchecks tb_gemm_sram -s gls_sim
  xsim gls_sim -runall
  ```
