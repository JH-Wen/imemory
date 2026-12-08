// iMemory：地点的本地化名称与足迹（新增端点，官方 App 不会调用，不影响兼容）。
import { Controller, Get, Query } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { Endpoint, HistoryBuilder } from 'src/decorators.js';
import type { AuthDto } from 'src/dtos/auth.dto.js';
import { ImemoryFootprintQueryDto, ImemoryFootprintResponseDto } from 'src/dtos/imemory-place.dto.js';
import { ApiTag, Permission } from 'src/enum.js';
import { Auth, Authenticated } from 'src/middleware/auth.guard.js';
import { ImemoryPlaceService } from 'src/services/imemory-place.service.js';

@ApiTags(ApiTag.Map)
@Controller('imemory/places')
export class ImemoryPlaceController {
  constructor(private service: ImemoryPlaceService) {}

  @Get('footprint')
  @Authenticated({ permission: Permission.MapRead })
  @Endpoint({
    summary: 'Retrieve the iMemory footprint',
    description:
      'Group own geotagged assets into regions (prefectures in Japan, prefecture-level cities in China, places elsewhere) and return localized names for every city in the places list.',
    history: new HistoryBuilder().added('v3.4.2').alpha('v3.4.2'),
  })
  getFootprint(@Auth() auth: AuthDto, @Query() dto: ImemoryFootprintQueryDto): Promise<ImemoryFootprintResponseDto> {
    return this.service.getFootprint(auth, dto);
  }
}
