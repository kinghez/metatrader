//+------------------------------------------------------------------+
//|                                                ObjectManager.mqh |
//|                                  Copyright 2026, InstitutionalSMC |
//|                             https://github.com/institutional-smc |
//+------------------------------------------------------------------+
#ifndef __IMSF_OBJECTMANAGER_MQH__
#define __IMSF_OBJECTMANAGER_MQH__

#include "Types.mqh"
#include "Settings.mqh"
#include "Utilities.mqh"
#include "MarketData.mqh"

//+------------------------------------------------------------------+
//| Class CObjectManager                                             |
//| Decoupled presentation engine managing on-chart graphical        |
//| objects (arrows, structure text, zones, Order Blocks, FVGs, HUD) |
//| with clean teardown and 100% headless bypass.                    |
//+------------------------------------------------------------------+
class CObjectManager
{
private:
   long                 m_chartId;
   string               m_prefix;
   bool                 m_enabled;
   bool                 m_showLabels;
   bool                 m_showPoints;
   bool                 m_showZones;
   bool                 m_showOrderBlocks;
   bool                 m_showFVGs;
   bool                 m_showLiquidity;
   color                m_highColor;
   color                m_lowColor;
   color                m_supplyColor;
   color                m_demandColor;
   color                m_obBullishColor;
   color                m_obBearishColor;
   color                m_fvgBullishColor;
   color                m_fvgBearishColor;
   color                m_liqPoolColor;
   int                  m_fontSize;

   // Shared rectangle renderer for Zones, Order Blocks, and Fair Value Gaps
   void DrawRectObject(const string objName,
                       const datetime startTime,
                       const double topPrice,
                       const datetime endTime,
                       const double bottomPrice,
                       const color rectColor)
   {
      if(ObjectFind(m_chartId, objName) < 0)
      {
         ObjectCreate(m_chartId, objName, OBJ_RECTANGLE, 0, startTime, topPrice, endTime, bottomPrice);
         ObjectSetInteger(m_chartId, objName, OBJPROP_COLOR, rectColor);
         ObjectSetInteger(m_chartId, objName, OBJPROP_BGCOLOR, rectColor);
         ObjectSetInteger(m_chartId, objName, OBJPROP_FILL, true);
         ObjectSetInteger(m_chartId, objName, OBJPROP_BACK, true);
         ObjectSetInteger(m_chartId, objName, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(m_chartId, objName, OBJPROP_HIDDEN, true);
      }
      else
      {
         ObjectSetDouble(m_chartId, objName, OBJPROP_PRICE, 0, topPrice);
         ObjectSetDouble(m_chartId, objName, OBJPROP_PRICE, 1, bottomPrice);
         ObjectSetInteger(m_chartId, objName, OBJPROP_TIME, 1, endTime);
      }
   }

public:
   // Default Constructor
   CObjectManager() :
      m_chartId(0),
      m_prefix(InpObjectNamePrefix),
      m_enabled(true),
      m_showLabels(InpShowSwingLabels),
      m_showPoints(InpShowSwingPoints),
      m_showZones(true),
      m_showOrderBlocks(true),
      m_showFVGs(true),
      m_showLiquidity(true),
      m_highColor(InpSwingHighColor),
      m_lowColor(InpSwingLowColor),
      m_supplyColor(C'255,190,190'),
      m_demandColor(C'190,240,190'),
      m_obBullishColor(C'160,220,255'),
      m_obBearishColor(C'255,180,180'),
      m_fvgBullishColor(C'200,240,255'),
      m_fvgBearishColor(C'255,220,220'),
      m_liqPoolColor(clrGold),
      m_fontSize(InpLabelFontSize)
   {
   }

   // Destructor
   ~CObjectManager()
   {
      DeleteAllObjects();
   }

   // Configuration & Headless Control
   void SetEnabled(const bool enabled)             { m_enabled = enabled; }
   bool IsEnabled() const                          { return m_enabled; }
   void SetPrefix(const string prefix)             { m_prefix = prefix; }
   string GetPrefix() const                        { return m_prefix; }
   void SetChartId(const long chartId)             { m_chartId = chartId; }
   void SetShowLabels(const bool show)             { m_showLabels = show; }
   void SetShowPoints(const bool show)             { m_showPoints = show; }
   void SetShowZones(const bool show)              { m_showZones = show; }
   void SetShowOrderBlocks(const bool show)        { m_showOrderBlocks = show; }
   void SetShowFVGs(const bool show)               { m_showFVGs = show; }
   void SetShowLiquidity(const bool show)          { m_showLiquidity = show; }

   //+------------------------------------------------------------------+
   //| Cleanly deletes all framework objects on the target chart        |
   //+------------------------------------------------------------------+
   void DeleteAllObjects()
   {
      if(m_chartId >= 0)
      {
         ObjectsDeleteAll(m_chartId, m_prefix);
         ChartRedraw(m_chartId);
      }
   }

   //+------------------------------------------------------------------+
   //| Clears analysis overlays while preserving Dashboard UI objects   |
   //+------------------------------------------------------------------+
   void ClearAnalysisObjects()
   {
      if(m_chartId < 0)
         return;

      string tags[] = {"ARW_", "LBL_", "ZONE_", "OB_", "FVG_", "LIQ_", "SWEEP_", "HUD_BIAS"};
      for(int i = 0; i < ArraySize(tags); i++)
         ObjectsDeleteAll(m_chartId, m_prefix + tags[i]);
   }

   //+------------------------------------------------------------------+
   //| Renders a single swing point (Arrow + Structure Label)           |
   //+------------------------------------------------------------------+
   void DrawSwingPoint(const CSwingPoint* swing)
   {
      if(!m_enabled || swing == NULL || !swing.IsConfirmed())
         return;

      string timeStr = IntegerToString((long)swing.Time());

      // 1. Draw Pivot Arrow
      if(m_showPoints)
      {
         string arrowName = m_prefix + (swing.IsHigh() ? "ARW_H_" : "ARW_L_") + timeStr;
         ENUM_OBJECT arrowType = swing.IsHigh() ? OBJ_ARROW_DOWN : OBJ_ARROW_UP;

         if(ObjectFind(m_chartId, arrowName) < 0)
         {
            ObjectCreate(m_chartId, arrowName, arrowType, 0, swing.Time(), swing.Price());
            ObjectSetInteger(m_chartId, arrowName, OBJPROP_COLOR, swing.IsHigh() ? m_highColor : m_lowColor);
            ObjectSetInteger(m_chartId, arrowName, OBJPROP_WIDTH, 2);
            ObjectSetInteger(m_chartId, arrowName, OBJPROP_BACK, false);
            ObjectSetInteger(m_chartId, arrowName, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(m_chartId, arrowName, OBJPROP_HIDDEN, true);
            ObjectSetInteger(m_chartId, arrowName, OBJPROP_ANCHOR, swing.IsHigh() ? ANCHOR_BOTTOM : ANCHOR_TOP);
         }
         else
         {
            ObjectMove(m_chartId, arrowName, 0, swing.Time(), swing.Price());
         }
      }

      // 2. Draw Structure Text Label
      if(m_showLabels && swing.StructureType() != STRUCTURE_NONE)
      {
         if((swing.StructureType() == STRUCTURE_HH && !InpShowHH) ||
            (swing.StructureType() == STRUCTURE_HL && !InpShowHL) ||
            (swing.StructureType() == STRUCTURE_LH && !InpShowLH) ||
            (swing.StructureType() == STRUCTURE_LL && !InpShowLL))
         {
            return;
         }

         string textName = m_prefix + "LBL_" + timeStr;
         string textLabel = CUtilities::StructureToString(swing.StructureType());

         if(ObjectFind(m_chartId, textName) < 0)
         {
            ObjectCreate(m_chartId, textName, OBJ_TEXT, 0, swing.Time(), swing.Price());
            ObjectSetString(m_chartId, textName, OBJPROP_TEXT, textLabel);
            ObjectSetString(m_chartId, textName, OBJPROP_FONT, "Arial Bold");
            ObjectSetInteger(m_chartId, textName, OBJPROP_FONTSIZE, m_fontSize);
            ObjectSetInteger(m_chartId, textName, OBJPROP_COLOR, swing.IsHigh() ? m_highColor : m_lowColor);
            ObjectSetInteger(m_chartId, textName, OBJPROP_ANCHOR, swing.IsHigh() ? ANCHOR_LOWER : ANCHOR_UPPER);
            ObjectSetInteger(m_chartId, textName, OBJPROP_BACK, false);
            ObjectSetInteger(m_chartId, textName, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(m_chartId, textName, OBJPROP_HIDDEN, true);
         }
         else
         {
            ObjectSetString(m_chartId, textName, OBJPROP_TEXT, textLabel);
            ObjectMove(m_chartId, textName, 0, swing.Time(), swing.Price());
         }
      }
   }

   //+------------------------------------------------------------------+
   //| Renders an institutional Supply or Demand Zone rectangle         |
   //+------------------------------------------------------------------+
   void DrawZone(const SZone &zone)
   {
      if(!m_enabled || !m_showZones || zone.mitigationState == STATE_MITIGATED)
         return;

      string zoneName = m_prefix + "ZONE_" + ((zone.type == ZONE_SUPPLY) ? "SUP_" : "DEM_") + IntegerToString((long)zone.id);
      color  zoneColor = (zone.type == ZONE_SUPPLY) ? m_supplyColor : m_demandColor;

      long periodSec = PeriodSeconds(PERIOD_CURRENT);
      if(periodSec <= 0) periodSec = 3600;
      datetime futureTime = (datetime)(TimeCurrent() + (periodSec * 20));

      DrawRectObject(zoneName, zone.creationTime, zone.topPrice, futureTime, zone.bottomPrice, zoneColor);
   }

   //+------------------------------------------------------------------+
   //| Renders an institutional Order Block (OB)                        |
   //+------------------------------------------------------------------+
   void DrawOrderBlock(const SOrderBlock &ob)
   {
      if(!m_enabled || !m_showOrderBlocks || ob.isMitigated)
         return;

      string obName = m_prefix + "OB_" + (ob.isBullish ? "BULL_" : "BEAR_") + IntegerToString((long)ob.id);
      color  obColor = ob.isBullish ? m_obBullishColor : m_obBearishColor;

      long periodSec = PeriodSeconds(PERIOD_CURRENT);
      if(periodSec <= 0) periodSec = 3600;
      datetime futureTime = (datetime)(TimeCurrent() + (periodSec * 15));

      DrawRectObject(obName, ob.time, ob.highPrice, futureTime, ob.lowPrice, obColor);
   }

   //+------------------------------------------------------------------+
   //| Renders a 3-candle Fair Value Gap (FVG)                          |
   //+------------------------------------------------------------------+
   void DrawFVG(const SFairValueGap &fvg)
   {
      if(!m_enabled || !m_showFVGs || fvg.state == STATE_MITIGATED)
         return;

      string fvgName = m_prefix + "FVG_" + (fvg.isBullish ? "BULL_" : "BEAR_") + IntegerToString((long)fvg.id);
      color  fvgColor = fvg.isBullish ? m_fvgBullishColor : m_fvgBearishColor;

      long periodSec = PeriodSeconds(PERIOD_CURRENT);
      if(periodSec <= 0) periodSec = 3600;
      datetime futureTime = (datetime)(TimeCurrent() + (periodSec * 10));

      DrawRectObject(fvgName, fvg.time, fvg.topPrice, futureTime, fvg.bottomPrice, fvgColor);
   }

   //+------------------------------------------------------------------+
   //| Renders an Equal Highs (EQH) / Equal Lows (EQL) Liquidity Pool   |
   //+------------------------------------------------------------------+
   void DrawLiquidityPool(const SLiquidityPool &pool)
   {
      if(!m_enabled || !m_showLiquidity || pool.isSwept || pool.type == LIQ_NONE)
         return;

      string tag = (pool.type == LIQ_EQH) ? "EQH_" : "EQL_";
      string lineName = m_prefix + "LIQ_" + tag + IntegerToString((long)pool.id);
      string lblName  = m_prefix + "LIQ_LBL_" + tag + IntegerToString((long)pool.id);
      string lblText  = StringFormat("%s (%dx)", (pool.type == LIQ_EQH ? "EQH" : "EQL"), pool.touchCount);

      long periodSec = PeriodSeconds(PERIOD_CURRENT);
      if(periodSec <= 0) periodSec = 3600;
      datetime futureTime = (datetime)(TimeCurrent() + (periodSec * 12));

      if(ObjectFind(m_chartId, lineName) < 0)
      {
         ObjectCreate(m_chartId, lineName, OBJ_TREND, 0, pool.firstTime, pool.price, futureTime, pool.price);
         ObjectSetInteger(m_chartId, lineName, OBJPROP_COLOR, m_liqPoolColor);
         ObjectSetInteger(m_chartId, lineName, OBJPROP_STYLE, STYLE_DASH);
         ObjectSetInteger(m_chartId, lineName, OBJPROP_WIDTH, 1);
         ObjectSetInteger(m_chartId, lineName, OBJPROP_RAY_RIGHT, false);
         ObjectSetInteger(m_chartId, lineName, OBJPROP_BACK, true);
         ObjectSetInteger(m_chartId, lineName, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(m_chartId, lineName, OBJPROP_HIDDEN, true);
      }
      else
      {
         ObjectSetDouble(m_chartId, lineName, OBJPROP_PRICE, 0, pool.price);
         ObjectSetDouble(m_chartId, lineName, OBJPROP_PRICE, 1, pool.price);
         ObjectSetInteger(m_chartId, lineName, OBJPROP_TIME, 1, futureTime);
      }

      if(ObjectFind(m_chartId, lblName) < 0)
      {
         ObjectCreate(m_chartId, lblName, OBJ_TEXT, 0, pool.lastTime, pool.price);
         ObjectSetString(m_chartId, lblName, OBJPROP_TEXT, lblText);
         ObjectSetString(m_chartId, lblName, OBJPROP_FONT, "Arial Bold");
         ObjectSetInteger(m_chartId, lblName, OBJPROP_FONTSIZE, 8);
         ObjectSetInteger(m_chartId, lblName, OBJPROP_COLOR, m_liqPoolColor);
         ObjectSetInteger(m_chartId, lblName, OBJPROP_ANCHOR, (pool.type == LIQ_EQH) ? ANCHOR_LOWER : ANCHOR_UPPER);
         ObjectSetInteger(m_chartId, lblName, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(m_chartId, lblName, OBJPROP_HIDDEN, true);
      }
      else
      {
         ObjectSetString(m_chartId, lblName, OBJPROP_TEXT, lblText);
         ObjectMove(m_chartId, lblName, 0, pool.lastTime, pool.price);
      }
   }

   //+------------------------------------------------------------------+
   //| Renders a Liquidity Sweep alert marker                           |
   //+------------------------------------------------------------------+
   void DrawSweep(const SLiquiditySweep &sweep)
   {
      if(!m_enabled || !m_showLiquidity || sweep.time == 0)
         return;

      string dirTag    = sweep.isBullishSweep ? "BULL_" : "BEAR_";
      string sweepName = m_prefix + "SWEEP_" + dirTag + IntegerToString((long)sweep.id);
      string poolNote  = "";
      if(sweep.isPoolSweep)
         poolNote = (sweep.poolType == LIQ_EQH) ? " [EQH]" : ((sweep.poolType == LIQ_EQL) ? " [EQL]" : "");

      string sweepText  = (sweep.isBullishSweep ? "▲ LIQ SWEEP (SELL-SIDE)" : "▼ LIQ SWEEP (BUY-SIDE)") + poolNote;
      color  sweepColor = sweep.isBullishSweep ? m_highColor : m_lowColor;

      if(ObjectFind(m_chartId, sweepName) < 0)
      {
         ObjectCreate(m_chartId, sweepName, OBJ_TEXT, 0, sweep.time, sweep.extremeWickPrice);
         ObjectSetString(m_chartId, sweepName, OBJPROP_TEXT, sweepText);
         ObjectSetString(m_chartId, sweepName, OBJPROP_FONT, "Arial Bold");
         ObjectSetInteger(m_chartId, sweepName, OBJPROP_FONTSIZE, 9);
         ObjectSetInteger(m_chartId, sweepName, OBJPROP_COLOR, sweepColor);
         ObjectSetInteger(m_chartId, sweepName, OBJPROP_ANCHOR, sweep.isBullishSweep ? ANCHOR_UPPER : ANCHOR_LOWER);
         ObjectSetInteger(m_chartId, sweepName, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(m_chartId, sweepName, OBJPROP_HIDDEN, true);
      }
      else
      {
         ObjectSetString(m_chartId, sweepName, OBJPROP_TEXT, sweepText);
         ObjectMove(m_chartId, sweepName, 0, sweep.time, sweep.extremeWickPrice);
      }
   }

   //+------------------------------------------------------------------+
   //| Rendering Loops                                                  |
   //+------------------------------------------------------------------+
   void RenderAllSwings(const CMarketData &marketData)
   {
      if(!m_enabled) return;
      int total = marketData.TotalSwings();
      for(int i = 0; i < total; i++)
      {
         CSwingPoint* swing = marketData.GetSwing(i);
         if(CheckPointer(swing) != POINTER_INVALID)
            DrawSwingPoint(swing);
      }
      ChartRedraw(m_chartId);
   }

   void RenderAllZones(const CMarketData &marketData)
   {
      if(!m_enabled || !m_showZones) return;
      int total = marketData.TotalZones();
      for(int i = 0; i < total; i++)
      {
         SZone z;
         if(marketData.GetZone(i, z))
            DrawZone(z);
      }
      ChartRedraw(m_chartId);
   }

   void RenderAllOrderBlocks(const CMarketData &marketData)
   {
      if(!m_enabled || !m_showOrderBlocks) return;
      int total = marketData.TotalOrderBlocks();
      for(int i = 0; i < total; i++)
      {
         SOrderBlock ob;
         if(marketData.GetOrderBlock(i, ob))
            DrawOrderBlock(ob);
      }
      ChartRedraw(m_chartId);
   }

   void RenderAllFVGs(const CMarketData &marketData)
   {
      if(!m_enabled || !m_showFVGs) return;
      int total = marketData.TotalFVGs();
      for(int i = 0; i < total; i++)
      {
         SFairValueGap f;
         if(marketData.GetFVG(i, f))
            DrawFVG(f);
      }
      ChartRedraw(m_chartId);
   }

   void RenderAllLiquidityPools(const CMarketData &marketData)
   {
      if(!m_enabled || !m_showLiquidity) return;
      int total = marketData.TotalLiquidityPools();
      for(int i = 0; i < total; i++)
      {
         SLiquidityPool p;
         if(marketData.GetLiquidityPool(i, p))
            DrawLiquidityPool(p);
      }
      ChartRedraw(m_chartId);
   }

   void RenderAllSweeps(const CMarketData &marketData)
   {
      if(!m_enabled || !m_showLiquidity) return;
      int total = marketData.TotalSweeps();
      for(int i = 0; i < total; i++)
      {
         SLiquiditySweep s;
         if(marketData.GetSweep(i, s))
            DrawSweep(s);
      }
      ChartRedraw(m_chartId);
   }

   //+------------------------------------------------------------------+
   //| On-chart Status HUD displaying Trend Bias and Full SMC Metrics   |
   //+------------------------------------------------------------------+
   void DrawTrendBiasHUD(const ENUM_TREND_BIAS bias, const string sequence,
                         const int swingsCount, const int zonesCount = 0,
                         const int obCount = 0, const int fvgCount = 0)
   {
      if(!m_enabled) return;

      string hudName = m_prefix + "HUD_BIAS";
      string biasStr = (bias == BIAS_BULLISH) ? "BULLISH" : ((bias == BIAS_BEARISH) ? "BEARISH" : "NEUTRAL");
      color  biasClr = (bias == BIAS_BULLISH) ? m_highColor : ((bias == BIAS_BEARISH) ? m_lowColor : clrSilver);

      string text = StringFormat("IMSF SMC: [%s] | Swings: %d | Zones: %d | OB: %d | FVG: %d | Flow: %s",
                                 biasStr, swingsCount, zonesCount, obCount, fvgCount, sequence);

      if(ObjectFind(m_chartId, hudName) < 0)
      {
         ObjectCreate(m_chartId, hudName, OBJ_LABEL, 0, 0, 0);
         ObjectSetInteger(m_chartId, hudName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(m_chartId, hudName, OBJPROP_XDISTANCE, 15);
         ObjectSetInteger(m_chartId, hudName, OBJPROP_YDISTANCE, 20);
         ObjectSetString(m_chartId, hudName, OBJPROP_FONT, "Segoe UI Semibold");
         ObjectSetInteger(m_chartId, hudName, OBJPROP_FONTSIZE, 9);
         ObjectSetInteger(m_chartId, hudName, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(m_chartId, hudName, OBJPROP_HIDDEN, true);
      }

      ObjectSetString(m_chartId, hudName, OBJPROP_TEXT, text);
      ObjectSetInteger(m_chartId, hudName, OBJPROP_COLOR, biasClr);
      ChartRedraw(m_chartId);
   }
};

#endif // __IMSF_OBJECTMANAGER_MQH__
