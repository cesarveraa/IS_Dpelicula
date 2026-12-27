import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../estado.dart';
import '../estilo.dart';
import '../modelos.dart';
import '../piezas.dart';

const _barra = Color(0xFFD98204), _raya = Color(0xFFE2E0EA);
const _letra = TextStyle(fontFamily: 'Schibsted', color: gris, fontSize: 11.5);

/// El panel de control, con los siete gráficos.
class PanelDeControl extends StatelessWidget {
  const PanelDeControl({super.key});

  @override
  Widget build(BuildContext context) => Pagina(
    titulo: 'Panel de Control',
    ancho: 1200,
    children: [
      Cargado(panelProvider, (p) {
        final graficos = [
          _Caja('Entradas al sistema', 'Los últimos 14 días', _Dona(p.bien, p.mal)),
          _Caja('Intentos por usuario', 'Los que más entraron en 14 días', _Horizontal(p.porPersona.take(8).toList())),
          _Caja('Intentos por día', 'Con y sin éxito', _Linea(p.porDia)),
          _Caja('Hora de los inicios de sesión', 'Cuántos hubo en cada hora del día', _Horas(p.porHora)),
          _Caja('Ventas de entradas por película', 'Butacas vendidas en total', _Horizontal(p.ventas)),
          _Caja('Calificación promedio por género', 'Sobre 10', _Horizontal(p.promedios, tope: 10, decimales: 1)),
          _Caja('Películas por género', 'Una película puede tener varios', _Horizontal(p.generos)),
        ];
        return LayoutBuilder(
          builder: (_, c) {
            final ancho = c.maxWidth >= 720 ? (c.maxWidth - 16) / 2 : c.maxWidth;
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [for (final (i, g) in graficos.indexed) SizedBox(width: i == graficos.length - 1 ? c.maxWidth : ancho, height: 330, child: g)],
            );
          },
        );
      }),
    ],
  );
}

class _Caja extends StatelessWidget {
  const _Caja(this.titulo, this.nota, this.grafico);
  final String titulo, nota;
  final Widget grafico;

  @override
  Widget build(BuildContext context) => Tarjeta(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Nombre(titulo, lineas: 1),
        Text(nota, style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 16),
        Expanded(child: grafico),
      ],
    ),
  );
}

class _Dona extends StatelessWidget {
  const _Dona(this.bien, this.mal);
  final int bien, mal;

  @override
  Widget build(BuildContext context) {
    final total = bien + mal;
    if (total == 0) return const Center(child: Text('Todavía nadie entró.'));
    Widget dato(IconData i, Color c, String t, int n) => Row(
      spacing: 8,
      children: [
        Icon(i, color: c, size: 20),
        Expanded(
          child: Text('$t: $n (${(n * 100 / total).round()} %)', style: const TextStyle(color: noche)),
        ),
      ],
    );
    return Row(
      spacing: 16,
      children: [
        Expanded(
          child: PieChart(
            PieChartData(
              sectionsSpace: 3,
              centerSpaceRadius: 46,
              startDegreeOffset: -90,
              sections: [
                for (final (n, c) in [(bien, verde), (mal, rojo)]) PieChartSectionData(value: n.toDouble(), color: c, radius: 30, showTitle: false),
              ],
            ),
          ),
        ),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, spacing: 12, children: [dato(Icons.check_circle, verde, 'Entraron', bien), dato(Icons.cancel, rojo, 'No pudieron', mal)]),
        ),
      ],
    );
  }
}

/// Barras acostadas, con el nombre y el valor escritos.
class _Horizontal extends StatelessWidget {
  const _Horizontal(this.datos, {this.tope, this.decimales = 0});
  final List<Cantidad> datos;
  final double? tope;
  final int decimales;

  @override
  Widget build(BuildContext context) {
    if (datos.isEmpty) return const Center(child: Text('Todavía no hay datos.'));
    final mayor = tope ?? datos.map((d) => d.n).reduce(max).toDouble();
    return LayoutBuilder(
      builder: (_, c) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: c.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final d in datos)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    spacing: 10,
                    children: [
                      SizedBox(
                        width: c.maxWidth * .38,
                        child: Text(d.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: const TextStyle(fontSize: 13)),
                      ),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: mayor == 0 ? 0 : (d.n / mayor).clamp(0, 1).toDouble(),
                            child: Container(
                              height: 16,
                              decoration: const BoxDecoration(
                                color: _barra,
                                borderRadius: BorderRadius.horizontal(right: Radius.circular(4)),
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 34,
                        child: Text(
                          d.n.toStringAsFixed(decimales).replaceAll('.', ','),
                          style: const TextStyle(color: noche, fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

FlTitlesData _titulos(double paso, String Function(double) abajo) => FlTitlesData(
  topTitles: const AxisTitles(),
  rightTitles: const AxisTitles(),
  leftTitles: AxisTitles(
    sideTitles: SideTitles(
      showTitles: true,
      reservedSize: 28,
      interval: paso,
      getTitlesWidget: (v, m) => v == m.max && v % paso != 0 ? const SizedBox() : Text('${v.toInt()}', style: _letra),
    ),
  ),
  bottomTitles: AxisTitles(
    sideTitles: SideTitles(
      showTitles: true,
      reservedSize: 24,
      interval: 1,
      getTitlesWidget: (v, m) => SideTitleWidget(
        meta: m,
        child: Text(abajo(v), style: _letra),
      ),
    ),
  ),
);
FlGridData _rejilla(double paso) => FlGridData(
  drawVerticalLine: false,
  horizontalInterval: paso,
  getDrawingHorizontalLine: (_) => const FlLine(color: _raya, strokeWidth: 1),
);
double _paso(int mayor) => max(1, (mayor / 4).ceil()).toDouble();

class _Linea extends StatelessWidget {
  const _Linea(this.dias);
  final List<({DateTime dia, int n})> dias;

  @override
  Widget build(BuildContext context) {
    final mayor = dias.map((d) => d.n).fold(0, max), paso = _paso(mayor);
    return LineChart(
      LineChartData(
        minY: 0,
        maxY: paso * 4 + (mayor == paso * 4 ? paso * .2 : 0),
        borderData: FlBorderData(show: false),
        gridData: _rejilla(paso),
        titlesData: _titulos(paso, (v) {
          final d = dias[v.toInt()].dia;
          return (dias.length - 1 - v) % 3 == 0 ? '${d.day}/${d.month}' : '';
        }),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => noche,
            getTooltipItems: (p) => [for (final x in p) LineTooltipItem('${fechaCorta(dias[x.x.toInt()].dia)}: ${x.y.toInt()}', const TextStyle(color: Colors.white, fontFamily: 'Schibsted'))],
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: [for (final (i, d) in dias.indexed) FlSpot(i.toDouble(), d.n.toDouble())],
            color: _barra,
            barWidth: 2.5,
            dotData: FlDotData(
              getDotPainter: (_, _, _, _) => FlDotCirclePainter(radius: 4, color: _barra, strokeColor: papel, strokeWidth: 2),
            ),
          ),
        ],
      ),
    );
  }
}

class _Horas extends StatelessWidget {
  const _Horas(this.horas);
  final Map<int, int> horas;

  @override
  Widget build(BuildContext context) {
    final mayor = horas.values.fold(0, max), paso = _paso(mayor);
    return LayoutBuilder(
      builder: (_, c) => BarChart(
        BarChartData(
          maxY: paso * 4,
          borderData: FlBorderData(show: false),
          gridData: _rejilla(paso),
          titlesData: _titulos(paso, (v) => v % 4 == 0 ? '${v.toInt()}:00' : ''),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => noche,
              getTooltipItem: (g, _, r, _) => BarTooltipItem('${g.x}:00 · ${r.toY.toInt()}', const TextStyle(color: Colors.white, fontFamily: 'Schibsted')),
            ),
          ),
          barGroups: [
            for (var h = 0; h < 24; h++)
              BarChartGroupData(
                x: h,
                barRods: [
                  BarChartRodData(
                    toY: (horas[h] ?? 0).toDouble(),
                    color: _barra,
                    width: ((c.maxWidth - 28) / 24 - 3).clamp(4, 18),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
