# ProcessDesignKit — Thư viện Công nghệ (FreePDK45 45nm & SkyWater SKY130 130nm)

Thư mục này chứa hai bộ thư viện cổng logic chuẩn mã nguồn mở, chỉ giữ lại đúng các file cần thiết cho luồng **RTL → Tổng hợp mạch (Synthesis) → Mô phỏng mức cổng (Gate-Level Simulation)**:

- **`freepdk-45nm/`** — **FreePDK45 (CMOS 45nm) + NanGate Open Cell Library**, tinh gọn từ [mflowgen/freepdk-45nm](https://github.com/mflowgen/freepdk-45nm). Đây là thư viện **chính** được `tiny_npu_sram_macro` sử dụng để khớp với các khối SRAM Macro OpenRAM 45nm.
- **`pdk_sky130nm/`** — **SkyWater SKY130 (CMOS 130nm, High-Density cells)**, đính kèm riêng để cộng đồng trên GitHub có thể tổng hợp và chạy mô phỏng mức cổng trên tiến trình mở 130nm.

## Cấu trúc thư mục

```text
ProcessDesignKit/
├── README.md
├── freepdk-45nm/
│   ├── stdcells.lib                       # Liberty — Typical corner (TT, 1.10V, 25°C)
│   ├── stdcells-wc.lib                    # Liberty — Worst-case / Slow corner (SS, 0.95V, 125°C)
│   ├── stdcells-bc.lib                    # Liberty — Best-case / Fast corner (FF, 1.25V, 0°C)
│   ├── stdcells.v                         # Mô hình Verilog-2001 của Standard Cell (GLS)
│   └── README.md                          # Ghi chú bản quyền gốc từ mflowgen/freepdk-45nm
└── pdk_sky130nm/
    ├── sky130_fd_sc_hd__tt_025C_1v80.lib  # Liberty — Typical corner (TT, 1.80V, 25°C, HD)
    ├── sky130_fd_sc_hd.v                  # Mô hình Verilog của Standard Cell Sky130 HD (GLS)
    └── primitives.v                       # Các primitive/UDP nền bắt buộc khi biên dịch GLS
```

## Ý nghĩa các file chính

### 1. FreePDK45 (`freepdk-45nm/`) — dùng cho `tiny_npu_sram_macro`
- **`.lib` (Liberty Timing & Power Library)** — dùng cho **Synthesis & STA** (Cadence Genus, Yosys, OpenSTA):
  - `stdcells.lib`: *Typical* (1.10V, 25°C) — tổng hợp điển hình.
  - `stdcells-wc.lib`: *Worst-case / Slow* (0.95V, 125°C) — kiểm tra Setup timing.
  - `stdcells-bc.lib`: *Best-case / Fast* (1.25V, 0°C) — kiểm tra Hold timing.
  - Script `tiny_npu_sram_macro/syn/scripts/run_genus.tcl` tự động trỏ thẳng tới `freepdk-45nm/stdcells.lib` (và fallback sang `pdk/NangateOpenCellLibrary_typical.lib` nếu đặt thư mục PDK riêng trên server).
- **`.v` (Verilog Standard Cell Model)** — dùng cho **Gate-Level Simulation (GLS)** (Cadence Xcelium, ModelSim/QuestaSim, Icarus Verilog, Vivado `xsim`):
  - `stdcells.v`: Mô tả logic và timing của chính các cổng trong `.lib`, cần nạp cùng Gate-Level Netlist sau tổng hợp.
  - Luôn truyền `-timescale 1ns/1ps` vì `stdcells.v` không khai báo sẵn timescale.

### 2. SkyWater SKY130 (`pdk_sky130nm/`) — đính kèm riêng cho GitHub
- **`sky130_fd_sc_hd__tt_025C_1v80.lib`**: Thư viện Liberty *Typical* (TT, 1.80V, 25°C) của bộ cell mật độ cao `sky130_fd_sc_hd`, dùng cho **Synthesis & STA** (Cadence Genus, Yosys, OpenSTA).
- **`sky130_fd_sc_hd.v`**: Mô hình Verilog mô tả logic và timing của các cell chuẩn `sky130_fd_sc_hd`, dùng cho **Gate-Level Simulation (GLS)**.
- **`primitives.v`**: Tập các UDP/primitive cơ bản mà `sky130_fd_sc_hd.v` gọi tới — **bắt buộc phải nạp cùng `sky130_fd_sc_hd.v`** khi biên dịch/chạy GLS (có thể thêm `-DFUNCTIONAL` nếu chạy mô phỏng chức năng zero-delay).

## Cách dùng nhanh

### FreePDK45 (luồng chính của `tiny_npu_sram_macro`)
- **Tổng hợp mạch (Cadence Genus trên `edu01`):**
  ```bash
  cd tiny_npu_sram_macro/syn
  ./run_syn.sh 10.0
  ```
- **Gate-Level Simulation (Cadence Xcelium):**
  ```bash
  # Zero-delay GLS:
  xrun -64bit -clean -timescale 1ns/1ps -nospecify -notimingchecks \
      ../../ProcessDesignKit/freepdk-45nm/stdcells.v \
      ../sram_macros/*.v outputs/gemm_top_netlist.v ../sim/tb_gemm_sram.v

  # Timing GLS (có file .sdf):
  xrun -64bit -clean -timescale 1ns/1ps -sdf_cmd_file sdf.cmd \
      ../../ProcessDesignKit/freepdk-45nm/stdcells.v \
      ../sram_macros/*.v outputs/gemm_top_netlist.v ../sim/tb_gemm_sram.v
  ```

### SkyWater SKY130 (tham khảo cho cộng đồng GitHub)
- **Synthesis (ví dụ với Yosys):**
  ```bash
  read_libs ProcessDesignKit/pdk_sky130nm/sky130_fd_sc_hd__tt_025C_1v80.lib
  # Hoặc trong Yosys: dfflibmap/abc -liberty ProcessDesignKit/pdk_sky130nm/sky130_fd_sc_hd__tt_025C_1v80.lib
  ```
- **Gate-Level Simulation (phải nạp cả `primitives.v` + `sky130_fd_sc_hd.v`):**
  ```bash
  # Zero-delay / functional GLS (thêm -DFUNCTIONAL nếu cần):
  xrun -64bit -clean -timescale 1ns/1ps -define FUNCTIONAL -nospecify -notimingchecks \
      ProcessDesignKit/pdk_sky130nm/primitives.v \
      ProcessDesignKit/pdk_sky130nm/sky130_fd_sc_hd.v \
      <netlist.v> <testbench.v>
  ```
